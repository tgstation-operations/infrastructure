{
  pkgs,
  inputs,
}: let
  inherit (pkgs) alejandra;
  fmt = import ./scripts/fmt.nix {inherit pkgs alejandra;};
  audit = import ./scripts/audit.nix {inherit pkgs fmt;};
  tofu = import ./scripts/tofu.nix {
    inherit pkgs;
    agenix = inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default;
  };
in {
  packages = {
    inherit fmt audit tofu;
    tgstation-website = pkgs.callPackage ./packages/tgstation-website/package.nix {};
    website-sprites = pkgs.writers.writePython3Bin "website-sprites" {libraries = [pkgs.python3Packages.pillow];} (builtins.readFile ../website/sprites/cut.py);
  };
  devShell = import ./devshell.nix {inherit pkgs inputs fmt audit;};
  checks = pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isx86_64 {
    rollback-root = import ./tests/rollback-root.nix {inherit pkgs inputs;};
    rollback-root-btrfs = import ./tests/rollback-root-btrfs.nix {inherit pkgs inputs;};
    tgstation-server = import ./tests/tgstation-server.nix {inherit pkgs inputs;};
    byond-authentication-bridge = import ./tests/byond-authentication-bridge.nix {inherit pkgs;};
    haproxy = import ./tests/haproxy.nix {inherit pkgs;};
    mariadb-dump = import ./tests/mariadb-dump.nix {inherit pkgs;};
    netbird-egress = import ./tests/netbird-egress.nix {inherit pkgs inputs;};
    superset = import ./tests/superset.nix {inherit pkgs;};
  };
}
