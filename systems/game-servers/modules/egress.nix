{
  config,
  lib,
  tg-globals,
  ...
}: let
  overlay = config.services.netbird.clients.default.interface;
  # While tailscale runs here its own traffic passes, and so does its exit
  # node's, which hides the address as well.
  tailscale = config.services.tailscale.enable;
in {
  # Egress goes through a relay, by NetBird's exit route.
  services.netbird.useRoutingFeatures = "client";
  # Not through a tailscale exit node as well. NetBird's own traffic skips its
  # exit route and would fall into tailscale's, and tailscale's own traffic
  # would be caught by NetBird's rule, ahead of tailscale's: each mesh would
  # carry the other, and both went down on blockmoths.
  services.tailscale.extraSetFlags = lib.mkIf tailscale ["--exit-node="];

  # NetBird looks its control plane up through the system resolver, whose
  # queries take the exit route like everything else. With every routing peer
  # down they go nowhere, and NetBird could not reach signal or the relay to
  # bring one back.
  networking.hosts.${tg-globals.netbird.address} = [tg-globals.netbird.domain];

  # The exit carries packets of up to 1280 bytes and drops larger ones without
  # a word, so QUIC's first packets, a little larger, never arrive and
  # cloudflared's tunnels never connect. TCP sizes itself from the overlay.
  systemd.services = lib.mapAttrs' (name: _:
    lib.nameValuePair "cloudflared-tunnel-${name}" {
      environment.TUNNEL_TRANSPORT_PROTOCOL = "http2";
    })
  config.services.cloudflared.tunnels;

  # Lookups go to these, through the exit, and not to what DHCP hands out: a
  # resolver on the LAN is let past the kill switch and resolves from the
  # host's own address, and Hetzner's answers only Hetzner's addresses.
  # resolved's module has NetworkManager hand it each connection's servers,
  # and NetworkManager's [global-dns] does not stop that: its resolved backend
  # ignores it.
  # https://gitlab.freedesktop.org/NetworkManager/NetworkManager/-/blob/1.56.0/src/core/dns/nm-dns-systemd-resolved.c
  networking.networkmanager.dns = lib.mkForce "none";
  networking.nameservers = [
    "9.9.9.9"
    "1.1.1.1"
  ];

  # When NetBird withdraws the exit route, because management stops handing it
  # out or the daemon stops, the uplink's default route takes over and traffic
  # leaves with this host's own address:
  # https://docs.netbird.io/manage/network-routes/use-cases/exit-nodes
  # Only the overlay, NetBird's own traffic, replies, and addresses that are
  # not on the internet are let past that. NetBird marks everything it sends
  # itself, WireGuard included:
  # https://github.com/netbirdio/netbird/blob/v0.82.0/client/net/fwmark.go
  networking.nftables.tables.egress = {
    family = "inet";
    content = let
      allowed = ''
        ct direction reply accept
        # A resolver on the LAN, which resolves from the host's own address,
        # however resolved came to know of it.
        meta l4proto { tcp, udp } th dport 53 reject with icmpx admin-prohibited
        ip daddr @not-internet accept
        ip6 daddr { fe80::/10, ff00::/8 } accept
        counter reject with icmpx admin-prohibited
      '';
    in ''
      set not-internet {
        type ipv4_addr
        flags interval
        elements = {
          10.0.0.0/8,
          100.64.0.0/10,
          169.254.0.0/16,
          172.16.0.0/12,
          192.168.0.0/16,
          224.0.0.0/4,
          255.255.255.255,
        }
      }

      chain output {
        type filter hook output priority filter; policy accept;
        oifname { "lo", "${overlay}" } accept
        meta mark 0x1bd00 accept
        # Lease renewals go to the provider's DHCP server by unicast, and
        # Hetzner's is on the internet.
        udp sport 68 udp dport 67 accept
        ${lib.optionalString tailscale ''
        oifname "tailscale0" accept
        meta mark & 0xff0000 == 0x80000 accept
      ''}
        ${allowed}
      }

      chain forward {
        type filter hook forward priority filter; policy accept;
        oifname "${overlay}" accept
        ${allowed}
      }
    '';
  };
}
