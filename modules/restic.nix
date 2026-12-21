{
  config,
  lib,
  pkgs,
  ...
}: let
  dump = "/persist/mariadb-dump";
in {
  age.secrets = {
    restic-b2-env.file = ../secrets/restic-b2-env.age;
    restic-b2-key.file = ../secrets/restic-b2-key.age;
  };

  services.restic = {
    backups.persist = {
      passwordFile = config.age.secrets.restic-b2-key.path;
      environmentFile = config.age.secrets.restic-b2-env.path;
      createWrapper = true;
      extraBackupArgs = [
        "-v"
        "-H ${config.networking.hostName}"
      ];
      # restic runs rclone with --b2-hard-delete by default. Without it a
      # deletion only hides the file, and the bucket's lifecycle rules decide
      # how long it is kept.
      extraOptions = [
        "rclone.args=\"serve restic --stdio\""
      ];
      rcloneConfig.type = "b2";
      repository = "rclone:b2:tgstation-backups-restic/restic";
      paths = [
        "/persist"
      ];
      inhibitsSleep = true;
      progressFps = 0.1;
      timerConfig = {
        OnCalendar = "12:00";
        Persistent = true;
        RandomizedDelaySec = "5m";
      };
    };
  };

  # MariaDB's files would be copied as they are written, which need not
  # restore, so each backup first dumps every database in one transaction.
  systemd.services = lib.mkIf config.services.mysql.enable {
    mariadb-dump = {
      description = "Dump MariaDB for the backup";
      after = ["mysql.service"];
      path = [config.services.mysql.package pkgs.zstd];
      serviceConfig = {
        Type = "oneshot";
        UMask = "0077";
      };
      script = ''
        set -o pipefail
        mkdir -p ${dump}
        mariadb-dump --all-databases --single-transaction --routines --events |
          zstd -q -T0 > ${dump}/all.sql.zst.tmp
        mv ${dump}/all.sql.zst.tmp ${dump}/all.sql.zst
      '';
    };
    restic-backups-persist = {
      requires = ["mariadb-dump.service"];
      after = ["mariadb-dump.service"];
    };
  };
}
