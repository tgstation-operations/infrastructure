{
  config,
  pkgs,
  lib,
  netbirdIPv4,
  enable-webui,
  ...
}: let
  package = import ./webui.nix {
    inherit lib pkgs;
  };
  webui-port = "3919";
  # The public halves of each node's /persist/garage/meta/node_key.
  nodeIds = {
    tgsatan = "72f76b955ffcb45e43150a3dc031a3a00111e1bf58a78919d886a2cdb1ce194f";
    blockmoths = "f7e406943d08fe0741bab5844286538abd92ee599ead4f2a25d6c53747c903dc";
  };
in {
  networking.firewall.interfaces.wt0.allowedTCPPorts = [
    3901 # RPC
  ];
  age.secrets.garage.file = ../../secrets/garage.age;

  # nixpkgs 26.11 marks Garage 1 end of life. Garage 2 has every node stopped
  # and restarted on it at once, after a metadata snapshot, so moving to it is a
  # migration of its own:
  # https://garagehq.deuxfleurs.fr/documentation/working-documents/migration-2/
  nixpkgs.config.permittedInsecurePackages = ["garage-1.3.1"];

  services = {
    garage = {
      enable = true;
      package = pkgs.garage_1; # Has to be set explicitly, to account for major version updates
      environmentFile = config.age.secrets.garage.path;
      settings = {
        # <https://garagehq.deuxfleurs.fr/documentation/reference-manual/configuration/>
        data_dir = "/persist/garage/data"; # This can be specified with an array of attribute sets instead to use multiple directories, if desired
        replication_factor = 2;
        metadata_dir = "/persist/garage/meta";
        db_engine = "lmdb";
        block_size = "1M"; # Default
        compression_level = 9;
        rpc_bind_addr = "[::]:3901";
        rpc_public_addr = "${netbirdIPv4}:3901";
        # A node otherwise dials its peers at the addresses it last stored for
        # them, and resolves these names again whenever it looks for peers.
        bootstrap_peers = lib.mapAttrsToList (name: id: "${id}@${name}.tg.internal:3901") (removeAttrs nodeIds [config.networking.hostName]);
        # rpc_secret is set by $GARAGE_RPC_SECRET
        s3_api = {
          s3_region = "garage";
          # Garage never sets TCP_NODELAY on its API connections, so over TCP an
          # object smaller than loopback's MSS waits for caddy's delayed ACK,
          # 40 ms per object. A Unix socket has no Nagle.
          api_bind_addr = "/run/garage/s3.sock";
          root_domain = ".s3.tgstation13.org";
        };
        s3_web = {
          s3_region = "garage";
          bind_addr = "127.0.0.1:3902";
          root_domain = ".s3-web.tgstation13.org";
        };
        # k2v_api = {
        #   api_bind_addr = "[::]:3904";
        # };
        admin = {
          api_bind_addr = "127.0.0.1:3903";
          # admin_token and metrics_token are set by $GARAGE_ADMIN_TOKEN and $GARAGE_METRICS_TOKEN respectively if desired
        };
      };
    };
    caddy.virtualHosts."garage.tgstation13.org" = lib.mkIf enable-webui {
      useACMEHost = "garage.tgstation13.org";
      extraConfig = ''
        encode gzip zstd
        reverse_proxy localhost:${webui-port}
      '';
    };
  };
  # All of this below disables dynamicuser and uses a specific user account for running garage
  # TODO: Make this use dynamicuser. I couldn't figure this out, so any work to use it instead per their security guidance is welcome - lorwp
  users.users.garage = {
    isSystemUser = true;
    group = "garage";
  };
  users.groups.garage = {};
  systemd.services = {
    garage = {
      serviceConfig = {
        User = "garage";
        Group = "garage";
        DynamicUser = false;
        RuntimeDirectory = "garage";
      };
    };

    garage-web-ui = lib.mkIf enable-webui {
      serviceConfig = {
        DynamicUser = true;
        SupplementaryGroups = "garage";
        Environment = "\"PORT=${webui-port}\" \"CONFIG_PATH=/etc/garage.toml\"";
        ExecStart = "${package}/bin/garage-webui";
      };
      wantedBy = ["multi-user.target"];
    };
  };

  security.acme.certs."garage.tgstation13.org" = lib.mkIf enable-webui {};
}
