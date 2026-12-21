{
  pkgs,
  inputs,
}: let
  inherit (pkgs) lib;
  inherit (inputs.self.colmena.meta) specialArgs;
  domain = "netbird.test";

  # Documentation addresses stand in for the internet. The framework's 192.168
  # vlans are not on the internet as far as the kill switch can tell, so a leak
  # to them would go unseen.
  public = {
    internet = "198.51.100.1";
    vpn = "198.51.100.2";
    exit1 = "198.51.100.3";
    exit2 = "198.51.100.4";
    router = "198.51.100.5";
  };
  # tgsatan's, pinned as flake.nix pins it.
  gameserverOverlay = "100.13.161.130";
  gamePort = 1337;
  whoamiPort = 80;
  # Somewhere that survives a reboot, as agenix's secrets do.
  setupKey = "/var/lib/netbird-test/setup-key";

  ca = pkgs.runCommand "netbird-test-ca" {nativeBuildInputs = [pkgs.minica];} ''
    mkdir $out
    cd $out
    minica --domains ${domain}
  '';

  vpnSecrets = {
    netbird-datastore-key = pkgs.writeText "datastore-key" "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=";
    netbird-idp-cookie-key = pkgs.writeText "idp-cookie-key" "0123456789abcdef0123456789abcdef";
    netbird-relay-secret = pkgs.writeText "relay-secret" "relay-secret";
    netbird-owner-hash = pkgs.writeText "owner-hash" "";
  };

  # agenix has no key to decrypt with in a test VM.
  ageStub = {options.age.secrets = lib.mkOption {type = lib.types.attrsOf lib.types.anything;};};

  onInternet = name: {
    virtualisation.vlans = [];
    virtualisation.interfaces.eth1.vlan = 1;
    networking.interfaces.eth1.ipv4.addresses = [
      {
        address = public.${name};
        prefixLength = 24;
      }
    ];
  };

  client = {
    imports = [ageStub];
    age.secrets.netbird-setup-key.path = setupKey;
    security.pki.certificateFiles = ["${ca}/minica.pem"];
  };
in
  pkgs.testers.runNixOSTest ({config, ...}: let
    routerLan = (builtins.head config.nodes.router.networking.interfaces.eth2.ipv4.addresses).address;
    gameserverLan = config.nodes.gameserver.networking.primaryIPAddress;

    exit = name: {
      imports = [../../systems/edge-nodes/base.nix client (onInternet name)];
      # colmena's nodes are evaluated systems, where the test's are configs.
      _module.args.nodes = lib.mkForce (builtins.mapAttrs (_: node: {config = node;}) config.nodes);
      tgstation.haproxy.relay-for = lib.mkForce ["gameserver"];
      # A relay without tailscale has it, as vinthill does.
      services.netbird.useRoutingFeatures = "server";
      networking.nameservers = [public.internet];
    };
  in {
    name = "netbird-egress";
    node.specialArgs =
      specialArgs
      // {
        tg-globals = lib.recursiveUpdate specialArgs.tg-globals {
          netbird = {
            inherit domain;
            address = public.vpn;
          };
        };
      };

    defaults = {
      imports = [../modules/haproxy];
      networking.nftables.enable = true;
      # As modules/base.nix has them on every host.
      networking.firewall = {
        filterForward = true;
        rejectPackets = true;
      };
      environment.systemPackages = [pkgs.curl pkgs.netcat-openbsd];
    };

    nodes = {
      internet = {
        imports = [(onInternet "internet")];
        services.dnsmasq = {
          enable = true;
          resolveLocalQueries = false;
          settings = {
            interface = "eth1";
            bind-interfaces = true;
            no-resolv = true;
            address = ["/${domain}/${public.vpn}" "/example.test/${public.internet}"];
          };
        };
        # Tells each caller the address it came from, as DreamDaemon's stand-in
        # does.
        systemd.services.whoami = {
          wantedBy = ["multi-user.target"];
          serviceConfig.ExecStart = import ./dreamdaemon.nix {
            inherit pkgs;
            port = whoamiPort;
          };
        };
        networking.firewall = {
          allowedTCPPorts = [53 whoamiPort];
          allowedUDPPorts = [53];
        };
        # Anything from the game server's own address, which the router puts
        # on whatever it lets out, but for its lease renewals.
        networking.nftables.tables.leaks = {
          family = "inet";
          content = ''
            chain input {
              type filter hook input priority filter - 1; policy accept;
              ip saddr ${public.router} udp dport 67 counter accept comment "dhcp"
              ip saddr ${public.router} counter comment "leak"
            }
          '';
        };
      };

      vpn = {
        imports = [../../systems/vpn/modules/netbird.nix ageStub (onInternet "vpn")];
        virtualisation.memorySize = 2048;
        # The modules refuse secrets in the store.
        environment.etc = lib.mapAttrs' (name: file: lib.nameValuePair "netbird-test/${name}" {source = file;}) vpnSecrets;
        age.secrets = builtins.mapAttrs (name: _: {path = "/etc/netbird-test/${name}";}) vpnSecrets;
        # With no owner, management waits for one to be set up through its API,
        # which can also hand out a token for the rest of the test.
        services.netbird.server.management.settings.EmbeddedIdP.Owner = lib.mkForce null;
        systemd.services.netbird-management.environment = {
          NB_SETUP_PAT_ENABLED = "true";
          # It would download its GeoLite database first, with no internet here.
          NB_DISABLE_GEOLOCATION = "true";
        };
        security.acme.certs = lib.mkForce {};
        services.caddy = {
          enable = true;
          virtualHosts.${domain} = {
            useACMEHost = lib.mkForce null;
            extraConfig = "tls ${ca}/${domain}/cert.pem ${ca}/${domain}/key.pem";
          };
        };
        security.pki.certificateFiles = ["${ca}/minica.pem"];
        networking.hosts.${public.vpn} = [domain];
        networking.firewall.allowedTCPPorts = [443];
      };

      exit1 = exit "exit1";
      exit2 = exit "exit2";

      # tgsatan's LAN and its router.
      router = {
        imports = [(onInternet "router")];
        virtualisation.interfaces.eth2 = {
          vlan = 2;
          assignIP = true;
        };
        networking.nat = {
          enable = true;
          externalInterface = "eth1";
          internalInterfaces = ["eth2"];
        };
        networking.firewall.filterForward = lib.mkForce false;
        # Lookups from the game server, as tgsatan's router would answer them.
        networking.nftables.tables.lan-dns = {
          family = "inet";
          content = ''
            chain input {
              type filter hook input priority filter - 1; policy accept;
              ip saddr ${gameserverLan} udp dport 53 counter
            }
          '';
        };
      };

      gameserver = {
        imports = [
          ../../modules/netbird.nix
          ../../systems/game-servers/modules/egress.nix
          client
        ];
        virtualisation.vlans = [2];
        environment.systemPackages = [pkgs.hping];
        networking = {
          defaultGateway = routerLan;
          # The module's resolvers are not on this internet.
          nameservers = lib.mkForce [public.internet];
        };
        tgstation.haproxy = {
          address = gameserverOverlay;
          games.sybil = gamePort;
        };
        systemd.services.dreamdaemon = {
          wantedBy = ["multi-user.target"];
          serviceConfig.ExecStart = import ./dreamdaemon.nix {
            inherit pkgs;
            port = gamePort;
          };
        };
      };
    };

    testScript = ''
      import json
      import re
      import shlex

      token = None


      def api(method, path, body=None):
          cmd = ["curl", "-sfS", "-X", method, f"https://${domain}/api{path}", "-H", "Content-Type: application/json"]
          if token is not None:
              cmd += ["-H", f"Authorization: Token {token}"]
          if body is not None:
              cmd += ["-d", json.dumps(body)]
          out = vpn.succeed(" ".join(shlex.quote(c) for c in cmd))
          return json.loads(out) if out.strip() else None


      whoami = "echo hi | nc -N -w 5 ${public.internet} ${toString whoamiPort}"


      def egress_from(address):
          gameserver.wait_until_succeeds(f"{whoami} | grep -Fx {address}")


      def leaks():
          out = internet.succeed("nft list chain inet leaks input")
          match = re.search(r'counter packets (\d+) bytes \d+ comment "leak"', out)
          assert match, out
          return int(match.group(1))


      def set_routes(enabled):
          for route_id, request in routes.items():
              api("PUT", f"/routes/{route_id}", {**request, "enabled": enabled})


      start_all()

      with subtest("the control plane is set up through its API"):
          setup = {"email": "admin@${domain}", "password": "Netbird-test-Passw0rd!", "name": "Admin", "create_pat": True, "pat_expire_in": 1}
          vpn.wait_until_succeeds(
              "curl -sfS -X POST https://${domain}/api/setup -H 'Content-Type: application/json' -d "
              + shlex.quote(json.dumps(setup))
              + " -o /root/setup.json"
          )
          token = json.loads(vpn.succeed("cat /root/setup.json"))["personal_access_token"]

          account = api("GET", "/accounts")[0]
          settings = account["settings"]
          settings["network_range"] = "100.13.0.0/16"
          settings["lazy_connection_enabled"] = True
          api("PUT", f"/accounts/{account['id']}", {"settings": settings})

          relay = api("POST", "/groups", {"name": "Relay"})["id"]
          game_server = api("POST", "/groups", {"name": "Game Server"})["id"]
          api("POST", "/policies", {
              "name": "Relay => Game Server Game Traffic",
              "enabled": True,
              "rules": [{
                  "name": "Relay => Game Server Game Traffic",
                  "enabled": True,
                  "action": "accept",
                  "bidirectional": False,
                  "protocol": "tcp",
                  "ports": ["${toString (gamePort + 10000)}"],
                  "sources": [relay],
                  "destinations": [game_server],
              }],
          })

      with subtest("the hosts join with their setup keys"):
          for machine, group in ((exit1, relay), (exit2, relay), (gameserver, game_server)):
              key = api("POST", "/setup-keys", {"name": machine.name, "type": "one-off", "expires_in": 86400, "auto_groups": [group], "usage_limit": 0})["key"]
              machine.wait_for_unit("netbird.service")
              machine.succeed(f"mkdir -p $(dirname ${setupKey}) && printf %s {shlex.quote(key)} > ${setupKey}")
              machine.succeed("systemctl restart netbird-login")
          for machine in (exit1, exit2, gameserver):
              machine.wait_until_succeeds("netbird status | grep -q '^Management: Connected'")

          peers = {p["name"]: p for p in api("GET", "/peers")}
          api("PUT", f"/peers/{peers['gameserver']['id']}", {
              "name": "gameserver",
              "ssh_enabled": False,
              "login_expiration_enabled": False,
              "inactivity_expiration_enabled": False,
              "ip": "${gameserverOverlay}",
          })
          gameserver.wait_until_succeeds("ip -4 -br addr show wt0 | grep -qF ${gameserverOverlay}/")

      with subtest("with no exit route, nothing leaves for the internet"):
          gameserver.fail(whoami)
          gameserver.fail("getent ahostsv4 example.test")
          assert leaks() == 0

      with subtest("egress leaves through the preferred exit, and so does DNS"):
          routes = {}
          for machine, metric in ((exit1, 100), (exit2, 200)):
              request = {
                  "description": machine.name,
                  "network_id": "egress",
                  "network": "0.0.0.0/0",
                  "peer": peers[machine.name]["id"],
                  "metric": metric,
                  "masquerade": True,
                  "enabled": True,
                  "keep_route": False,
                  "groups": [game_server],
              }
              routes[api("POST", "/routes", request)["id"]] = request
          egress_from("${public.exit1}")
          gameserver.succeed("getent ahostsv4 example.test | grep -q ${public.internet}")
          assert leaks() == 0

      with subtest("players reach the game through a relay"):
          internet.wait_until_succeeds("echo hi | nc -N -w 5 ${public.exit1} ${toString gamePort} | grep -Fx ${public.internet}")

      with subtest("egress fails over by metric, and comes back"):
          exit1.succeed("systemctl stop netbird")
          egress_from("${public.exit2}")
          exit1.succeed("systemctl start netbird")
          egress_from("${public.exit1}")
          assert leaks() == 0

      with subtest("with every exit down egress stops, and a restart in the meantime recovers"):
          exit1.succeed("systemctl stop netbird")
          exit2.succeed("systemctl stop netbird")
          gameserver.wait_until_fails(whoami)
          print(gameserver.succeed("ip route show table 7120"))
          gameserver.succeed("resolvectl flush-caches")
          gameserver.succeed("systemctl restart netbird")
          gameserver.wait_until_succeeds("netbird status | grep -q '^Management: Connected'")
          gameserver.fail(whoami)
          exit1.succeed("systemctl start netbird")
          exit2.succeed("systemctl start netbird")
          egress_from("${public.exit1}")
          assert leaks() == 0

      with subtest("a withdrawn route stops egress instead of letting it out the uplink"):
          set_routes(False)
          gameserver.wait_until_fails("ip route show table 7120 | grep -q '^default'")
          gameserver.fail(whoami)
          gameserver.succeed("nft list chain inet egress output | grep -Eq 'counter packets [1-9]'")
          assert leaks() == 0
          # A lease renewal still goes out the uplink, to the provider. Port 68 is
          # taken here, so the packet is crafted rather than sent from a socket.
          gameserver.execute("hping3 --udp --baseport 68 --keep --destport 67 --count 1 ${public.internet}")
          internet.wait_until_succeeds("nft list chain inet leaks input | grep -Eq 'packets [1-9][0-9]* bytes [0-9]+ accept comment \"dhcp\"'", timeout=30)
          assert leaks() == 0
          # Nor does a lookup reach a resolver on the LAN.
          gameserver.execute("hping3 --udp --destport 53 --count 1 ${routerLan}")
          router.succeed("sleep 2; nft list chain inet lan-dns input | grep -q 'counter packets 0 '")
          set_routes(True)
          egress_from("${public.exit1}")

      with subtest("restarting the daemon never lets egress out the uplink"):
          gameserver.succeed(f"systemd-run --unit=probe sh -c 'while :; do {whoami}; sleep 0.2; done'")
          gameserver.succeed("systemctl restart netbird")
          egress_from("${public.exit1}")
          gameserver.succeed("systemctl stop probe")
          assert leaks() == 0

      with subtest("a game server that boots while the control plane is down leaks nothing, and joins once it is back"):
          control_plane = "caddy netbird-management netbird-signal netbird-relay"
          vpn.succeed(f"systemctl stop {control_plane}")
          gameserver.shutdown()
          gameserver.start()
          gameserver.wait_for_unit("nftables.service")
          gameserver.wait_for_unit("netbird.service")
          gameserver.fail("ip link show wt0")
          gameserver.fail(whoami)
          gameserver.succeed("nft list chain inet egress output | grep -Eq 'counter packets [1-9]'")
          assert leaks() == 0
          vpn.succeed(f"systemctl start {control_plane}")
          gameserver.wait_until_succeeds("netbird status | grep -q '^Management: Connected'")
          egress_from("${public.exit1}")
          internet.wait_until_succeeds("echo hi | nc -N -w 5 ${public.exit1} ${toString gamePort} | grep -Fx ${public.internet}")
          assert leaks() == 0

      with subtest("without the kill switch the same withdrawal leaks, and the test sees it"):
          gameserver.succeed("nft delete table inet egress")
          set_routes(False)
          egress_from("${public.router}")
          assert leaks() > 0
    '';
  })
