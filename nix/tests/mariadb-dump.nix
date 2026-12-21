{pkgs}: let
  inherit (pkgs) lib;
  dump = "/persist/mariadb-dump/all.sql.zst";
in
  pkgs.testers.runNixOSTest {
    name = "mariadb-dump";

    nodes.machine = {
      imports = [
        ../../modules/maria.nix
        ../../modules/restic.nix
        # agenix has no key to decrypt with in a test VM.
        {options.age.secrets = lib.mkOption {type = lib.types.attrsOf lib.types.anything;};}
      ];
      age.secrets = {
        restic-b2-env.path = "/dev/null";
        restic-b2-key.path = "/dev/null";
      };
      environment.systemPackages = [pkgs.zstd];
    };

    testScript = ''
      machine.wait_for_unit("mysql.service")
      machine.succeed("mariadb -e 'CREATE DATABASE tgstation13; CREATE TABLE tgstation13.round (id INT); INSERT INTO tgstation13.round VALUES (1), (2), (3);'")

      with subtest("the backup waits for a dump, and needs one"):
          for prop in ("Requires", "After"):
              units = machine.succeed(f"systemctl show -p {prop} --value restic-backups-persist.service").split()
              assert "mariadb-dump.service" in units, (prop, units)

      with subtest("the dump restores a database dropped after it"):
          machine.succeed("systemctl start mariadb-dump.service")
          machine.succeed("stat -c %a ${dump} | grep -Fx 600")
          machine.succeed("mariadb -e 'DROP DATABASE tgstation13'")
          machine.succeed("zstd -dc ${dump} | mariadb")
          machine.succeed("mariadb -N -e 'SELECT COUNT(*) FROM tgstation13.round' | grep -Fx 3")

      with subtest("a dump that fails fails, and keeps the last good one"):
          machine.succeed("systemctl stop mysql.service")
          machine.fail("systemctl start mariadb-dump.service")
          machine.succeed("systemctl start mysql.service")
          machine.succeed("mariadb -e 'DROP DATABASE tgstation13'")
          machine.succeed("zstd -dc ${dump} | mariadb")
          machine.succeed("mariadb -N -e 'SELECT COUNT(*) FROM tgstation13.round' | grep -Fx 3")
    '';
  }
