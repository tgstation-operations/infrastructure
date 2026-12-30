{...}: {
  imports = [
    ../base.nix
    ../disko-ovh.nix
    ../modules/rollback-root.nix
  ];
  ## VINTHILL - Vint Hill, VA. Owned by the foundation
  networking.hostName = "vinthill";
  system.stateVersion = "26.05";

  # The exit route's forwarding, which the relays running tailscale get from
  # its routing features.
  services.netbird.useRoutingFeatures = "server";

  # OVH assigns the IPv6 address statically, with no router advertisement or
  # DHCPv6, and its gateway outside the address's /128. The profile is added
  # after NetworkManager starts, which would by then have brought ens3 up on a
  # default profile of its own and kept it.
  networking.networkmanager.settings.main.no-auto-default = "*";
  networking.networkmanager.ensureProfiles.profiles.ens3 = {
    connection = {
      id = "ens3";
      type = "ethernet";
      interface-name = "ens3";
    };
    ipv4.method = "auto";
    ipv6 = {
      method = "manual";
      address1 = "2604:2dc0:121::65b/128";
      route1 = "2604:2dc0:121::1/128";
      gateway = "2604:2dc0:121::1";
    };
  };

  environment.persistence."/persist/system" = {
    hideMounts = false;
    files = ["/etc/machine-id"];
    directories = [
      "/var/log"
      "/var/lib/nixos"
      "/var/lib/systemd/coredump"
      "/var/lib/systemd/timers"
      "/var/lib/netbird"
    ];
  };

  services.openssh.hostKeys = [
    {
      path = "/persist/ssh_host_ed25519_key";
      type = "ed25519";
    }
  ];
}
