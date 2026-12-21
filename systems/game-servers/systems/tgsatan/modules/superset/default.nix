{
  config,
  lib,
  pkgs,
  ...
}: let
  domain = "superset.tgstation13.org";
  # Only Operator Access reaches tgsatan on every port. 443 is open to the
  # webpanel groups, CI and the hosts as well.
  port = 8443;
  internalPort = 8088;
  # The container runs as this uid, and MariaDB's unix_socket authentication
  # maps it back to the user's name. podman takes it only as a number.
  id = 960;

  # Upstream's image ships no database drivers and no authlib, which the
  # forums' OAuth needs. psycopg2-binary's wheel is built for the image's
  # CPython 3.10; the others are pure Python.
  wheels = map pkgs.fetchurl [
    {
      url = "https://files.pythonhosted.org/packages/f8/00/3ed12264094ec91f534fae429945efbaa9f8c666f3aa7061cc3b2a26a0cd/authlib-1.6.7-py2.py3-none-any.whl";
      hash = "sha256-xjc0DZoCeJ0u+h0AOnQ30Q0+VlI3vLX8vGwTTHuVurA=";
    }
    {
      url = "https://files.pythonhosted.org/packages/a3/60/acffa1e7261fdc68fadf6f196b66058e03dcb3df239f2c0acbfd11165845/pymysql-1.2.4-py3-none-any.whl";
      hash = "sha256-4Wm+2QYWj//QCIkl9Fs98CTCd1xv0SjaDfdz1HxFiEA=";
    }
    {
      url = "https://files.pythonhosted.org/packages/bc/0d/486e3fa27f39a00168abfcf14a3d8444f437f4b755cc34316da1124f293d/psycopg2_binary-2.9.9-cp310-cp310-manylinux_2_17_x86_64.manylinux2014_x86_64.whl";
      hash = "sha256-7RGEq48RPo1mDOSaVjkMoYHymBBmrMJ89jfVweEM5G4=";
    }
  ];
  packages = pkgs.runCommand "superset-packages" {nativeBuildInputs = [pkgs.unzip];} ''
    mkdir $out
    for wheel in ${lib.escapeShellArgs wheels}; do
      unzip -q -o $wheel -d $out
    done
  '';
in {
  age.secrets.superset.file = ../../secrets/superset.age;

  users.users.superset = {
    isSystemUser = true;
    group = "superset";
    uid = id;
  };
  users.groups.superset.gid = id;

  systemd.tmpfiles.rules = ["d /persist/superset 0700 superset superset -"];

  services.mysql.ensureUsers = [
    {
      name = "superset";
      ensurePermissions."tgstation13.*" = "SELECT";
    }
  ];

  services.redis.servers.superset = {
    enable = true;
    port = 0;
    group = "superset";
    unixSocketPerm = 660;
  };

  virtualisation.oci-containers.containers.superset = {
    image = "apache/superset:6.1.0";
    imageFile = pkgs.dockerTools.pullImage {
      imageName = "apache/superset";
      imageDigest = "sha256:16b50bbef6648912a79e3293d418fefa743ce555d36c5af6b85d859119ed7f88";
      hash = "sha256-RR2DGREjLtJobf8M1uBfxny43HUj+irto+JdfVRB6Rw=";
      finalImageName = "apache/superset";
      finalImageTag = "6.1.0";
    };
    pull = "never";
    user = "${toString id}:${toString id}";
    cmd = ["sh" "-c" "superset db upgrade && superset init && exec /usr/bin/run-server.sh"];
    environment = {
      PYTHONPATH = "/app/pythonpath:/app/packages";
      SUPERSET_BIND_ADDRESS = "127.0.0.1";
      SUPERSET_PORT = toString internalPort;
      GUNICORN_TIMEOUT = "300";
    };
    # SUPERSET_SECRET_KEY, TG_OAUTH_CLIENT_ID and TG_OAUTH_CLIENT_SECRET
    environmentFiles = [config.age.secrets.superset.path];
    volumes = [
      "/persist/superset:/app/superset_home"
      "${./superset_config.py}:/app/pythonpath/superset_config.py:ro"
      "${packages}:/app/packages:ro"
      "/run/mysqld:/run/mysqld"
      "${dirOf config.services.redis.servers.superset.unixSocket}:/run/redis-superset"
    ];
    # The image's health check runs once at start, before gunicorn listens,
    # and its failed transient unit fails the switch. systemd supervises the
    # container already.
    extraOptions = ["--network=host" "--no-healthcheck"];
  };
  systemd.services.podman-superset = {
    after = ["mysql.service" "redis-superset.service"];
    requires = ["mysql.service" "redis-superset.service"];
  };

  security.acme.certs.${domain} = {};
  services.caddy.virtualHosts."${domain}:${toString port}" = {
    useACMEHost = domain;
    extraConfig = ''
      encode gzip zstd
      reverse_proxy localhost:${toString internalPort}
    '';
  };
  networking.firewall.interfaces.wt0.allowedTCPPorts = [port];
}
