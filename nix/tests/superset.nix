{pkgs}: let
  inherit (pkgs) lib;
  domain = "superset.tgstation13.org";
  url = "https://${domain}:8443";
  curl = "curl -sk --resolve ${domain}:8443:127.0.0.1";
in
  pkgs.testers.runNixOSTest {
    name = "superset";

    nodes.machine = {
      imports = [
        ../../systems/game-servers/systems/tgsatan/modules/superset
        # agenix has no key to decrypt with in a test VM.
        {options.age.secrets = lib.mkOption {type = lib.types.attrsOf lib.types.anything;};}
      ];

      virtualisation = {
        memorySize = 4096;
        cores = 2;
        diskSize = 8192;
      };

      age.secrets.superset.path = "${pkgs.writeText "superset.env" ''
        SUPERSET_SECRET_KEY=superset-test-secret-key-0123456789abcdef
        TG_OAUTH_CLIENT_ID=superset-test
        TG_OAUTH_CLIENT_SECRET=superset-test-secret
      ''}";

      services.mysql = {
        enable = true;
        package = pkgs.mariadb;
        initialDatabases = [
          {
            name = "tgstation13";
            schema = pkgs.writeText "tgstation13.sql" ''
              CREATE TABLE round (id INT);
              INSERT INTO round VALUES (1);
            '';
          }
        ];
      };

      # Let's Encrypt is out of reach, so caddy signs for itself.
      security.acme.certs = lib.mkForce {};
      services.caddy = {
        enable = true;
        virtualHosts."${domain}:8443" = {
          useACMEHost = lib.mkForce null;
          extraConfig = "tls internal";
        };
      };

      environment.systemPackages = [pkgs.curl];
    };

    testScript = {nodes, ...}: ''
      import shlex


      def in_superset(code):
          return f"podman exec superset python -c {shlex.quote(code)}"


      machine.wait_for_unit("podman-superset.service")
      machine.wait_until_succeeds("curl -sf http://127.0.0.1:8088/health | grep -Fx OK", timeout=900)

      with subtest("caddy serves it on its own port"):
          machine.wait_until_succeeds("${curl} -f ${url}/health | grep -Fx OK")
          # 7 is curl's failure to connect.
          status, out = machine.execute("curl -sS --max-time 5 http://${nodes.machine.networking.primaryIPAddress}:8088/health")
          assert status == 7, (status, out)

      with subtest("login goes to the forums, and back through caddy's port"):
          location = machine.succeed("${curl} -o /dev/null -w '%{redirect_url}' ${url}/login/tg")
          assert location.startswith("https://forums.tgstation13.org/app.php/tgapi/oauth/auth?"), location
          assert "redirect_uri=https%3A%2F%2F${domain}%3A8443%2Foauth-authorized%2Ftg" in location, location

      with subtest("it reads tgstation13 as superset by MariaDB's socket, and only reads"):
          engine = "import sqlalchemy as s; c = s.create_engine('mysql+pymysql://superset@localhost/tgstation13?unix_socket=/run/mysqld/mysqld.sock').connect(); "
          machine.succeed(in_superset(engine + "print(c.execute(s.text('SELECT id FROM round')).scalar())") + " | grep -Fx 1")
          status, out = machine.execute(in_superset(engine + "c.execute(s.text('INSERT INTO round VALUES (2)'))") + " 2>&1")
          assert status != 0 and "INSERT command denied" in out, out

      with subtest("the Postgres driver loads, and the cache answers on its socket"):
          machine.succeed(in_superset("import psycopg2, redis; assert redis.Redis(unix_socket_path='/run/redis-superset/redis.sock').ping()"))
    '';
  }
