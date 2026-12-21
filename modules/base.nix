{
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./node-exporter.nix
    ./systemd-exporter.nix
  ];

  security.sudo.execWheelOnly = true;
  security.sudo.extraConfig = ''
    Defaults lecture = never
  '';

  nix.package = pkgs.lix;

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://attic.tgstation13.org/tgstation-infrastructure"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "tgstation-infrastructure:07mCKRLs4Y+ietmQ5A1Wn3hRYHVUu1vZ20xPmwMyrBA="
    ];
    trusted-users = ["@wheel"];
  };

  nix.channel.enable = false;
  programs.command-not-found.enable = false;
  nixpkgs.config.allowUnfree = true;

  boot.kernelPackages = pkgs.linuxPackages;
  environment.systemPackages = with pkgs; [
    alejandra
    btop
    colmena
    duf
    dust
    ethtool
    fastfetch
    fd
    htop
    inxi
    lsd
    neovim
    networkd-dispatcher
    nil
    nixfmt
    pciutils
    restic
    ripgrep
    shellcheck
    tmux
    usbutils
  ];

  environment.enableAllTerminfo = true; # Enables (stable) terminfo for a bunch of extra terminals that aren't in ncurses yet (ghostty, alacritty, kitty, etc)
  time.timeZone = "Etc/UTC";
  services.timesyncd.enable = true;

  networking.firewall.enable = true;
  networking.firewall.rejectPackets = true;
  networking.firewall.filterForward = true;
  # Strict, as it was before NixOS 26.11 made "loose" the default. A host whose
  # tailscale routes as a client loosens it itself.
  networking.firewall.checkReversePath = lib.mkDefault true;

  security.apparmor.enable = true;

  i18n.defaultLocale = "en_US.UTF-8";

  zramSwap.enable = true;
  zramSwap.memoryPercent = 50;

  services.fwupd.enable = true;

  systemd.ctrlAltDelUnit = "do-nothing.target";

  systemd.targets."do-nothing" = {
    enable = true;
    description = "Do Nothing";
  };

  users.defaultUserShell = pkgs.bash;

  networking.networkmanager.enable = true;

  # Bunch of workarounds here due to https://github.com/NixOS/nixpkgs/issues/180175
  systemd.services.NetworkManager-wait-online.enable = false;

  systemd.services.tgstation-wait-online = {
    enable = true;
    description = "tgstation-NetworkManager-wait-online-replacement";
    requires = ["NetworkManager.service"];
    after = ["NetworkManager.service"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.networkmanager}/bin/nm-online -q";
      Environment = "NM_ONLINE_TIMEOUT=60";
    };
    wantedBy = ["network-online.target"];
  };

  networking.nftables.enable = true;

  hardware.enableRedistributableFirmware = true;

  security.sudo.wheelNeedsPassword = false;

  nix = {
    gc = {
      automatic = true;
      dates = "daily";
      options = "--delete-older-than 3d";
    };
    optimise = {
      automatic = true;
      dates = ["3:00"];
    };
  };

  programs.git = {
    enable = true;
    lfs.enable = true;
  };

  programs.fish.enable = true;
  programs.zsh.enable = true;

  # Raise UDP send/recv buffer size since we rely _very_ heavily on QUIC/WireGuard
  boot.kernel.sysctl."net.core.wmem_max" = 7500000;
  boot.kernel.sysctl."net.core.rmem_max" = 7500000;
}
