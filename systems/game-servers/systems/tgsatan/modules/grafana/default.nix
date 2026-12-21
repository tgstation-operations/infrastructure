{
  config,
  pkgs,
  ...
}: {
  age.secrets.grafana_smtp = {
    file = ../../secrets/grafana_smtp.age;
    owner = "${config.systemd.services.grafana.serviceConfig.User}";
  };

  age.secrets.grafana_db = {
    file = ../../secrets/grafana_db.age;
    owner = "${config.systemd.services.grafana.serviceConfig.User}";
  };

  age.secrets.grafana_admin = {
    file = ../../secrets/grafana_admin.age;
    owner = "${config.systemd.services.grafana.serviceConfig.User}";
  };

  networking.firewall.interfaces.wt0.allowedTCPPorts = [config.services.grafana.settings.server.http_port];

  services.grafana = {
    enable = true;
    dataDir = "/persist/grafana";

    settings = {
      analytics.reporting_enabled = false;

      security = {
        admin_email = "admin@tgstation13.org";
        admin_username = "admin";
        admin_password = "$__file{${config.age.secrets.grafana_admin.path}}";
        strict_transport_security = true;
        # The default nixpkgs dropped. Grafana encrypts the secrets in its
        # database with it, so changing it needs a re-encryption first.
        secret_key = "SW2YcwTIb9zpOOhoPsMm";
      };

      server = {
        http_addr = "::";
        http_port = 3000;
        protocol = "https";
        enforce_domain = false;
        enable_gzip = true;
        domain = "tgsatan.tg.internal";
        cookie_secure = true;
      };

      database = {
        type = "postgres";
        host = "127.0.0.1"; # Currently ran on tgsatan
        port = config.services.postgresql.settings.port;
        user = "grafana";
        password = "$__file{${config.age.secrets.grafana_db.path}}";
      };

      smtp = {
        enabled = true;
        host = "email-smtp.us-east-1.amazonaws.com";
        user = "AKIAQXPZC5MPNBDMISOP";
        password = "$__file{${config.age.secrets.grafana_smtp.path}}";
        from_address = "noreply@tgstation13.org";
      };
    };

    declarativePlugins = [
      # Put plugins here
      pkgs.grafanaPlugins.prometheus
    ];

    provision = {
      # enable = true; # TODO
      datasources.settings.datasources = [
        {
          name = "prometheus";
          type = "prometheus";
          access = "proxy";
          url = "http://127.0.0.1:9090"; # Change when prometheus is moved
          isDefault = true;
        }
      ];

      dashboards.path = ./dashboards; # TODO
    };
  };
}
