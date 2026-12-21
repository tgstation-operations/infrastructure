{
  config,
  pkgs,
  tg-globals,
  ...
}: let
  # Copied on its own, so the units depend on this file rather than on the
  # whole repository's source.
  awsEnv = builtins.path {path = ./aws.env;};
in {
  # For Unix sockets, unused for now
  systemd.tmpfiles.rules = [
    "d /run/caddy 644 ${config.services.caddy.user} ${config.services.caddy.group}"
    "d /run/php/caddy 770 ${config.services.caddy.user} ${config.services.caddy.group}"
  ];

  networking.firewall.interfaces.wt0 = {
    allowedTCPPorts = [
      80
      443
    ];
    allowedUDPPorts = [443];
  };
  age.secrets = {
    cloudflare-api.file = ../../../../../../secrets/cloudflare-api.age;
    aws_credentials.file = ../../secrets/aws_credentials.age;
  };
  security.acme = {
    acceptTerms = true;
    defaults = {
      dnsProvider = "cloudflare";
      email = "acme@tgstation13.org";
      credentialFiles = {
        "CF_DNS_API_TOKEN_FILE" = config.age.secrets.cloudflare-api.path;
      };
      server = "https://acme-v02.api.letsencrypt.org/directory"; # Production
    };
    certs = {
      "tgs.blockmoths.eu.tgstation13.org" = {
        dnsProvider = "route53";
        credentialFiles = {
          "AWS_SHARED_CREDENTIALS_FILE" = config.age.secrets.aws_credentials.path;
        };
        environmentFile = awsEnv;
      };
      "s3.tgstation13.org" = {};
      "s3-web.tgstation13.org" = {};
      "s3-web.blockmoths.eu.tgstation13.org" = {
        dnsProvider = "route53";
        credentialFiles = {
          "AWS_SHARED_CREDENTIALS_FILE" = config.age.secrets.aws_credentials.path;
        };
        environmentFile = awsEnv;
      };
      "admin.s3.blockmoths.eu.tgstation13.org" = {
        dnsProvider = "route53";
        credentialFiles = {
          "AWS_SHARED_CREDENTIALS_FILE" = config.age.secrets.aws_credentials.path;
        };
        environmentFile = awsEnv;
      };
      "s3.blockmoths.eu.tgstation13.org" = {
        dnsProvider = "route53";
        credentialFiles = {
          "AWS_SHARED_CREDENTIALS_FILE" = config.age.secrets.aws_credentials.path;
        };
        environmentFile = awsEnv;
      };
    };
  };
  users.users.php-caddy = {
    isSystemUser = true;
    extraGroups = [
      "caddy"
    ];
    group = "php-caddy";
  };
  users.groups.php-caddy = {};
  services.phpfpm.pools = {
    php-caddy = {
      user = "php-caddy";
      group = "caddy";
      phpPackage = pkgs.php84;
      settings = {
        "pm" = "dynamic";
        "pm.max_children" = 75;
        "pm.start_servers" = 10;
        "pm.min_spare_servers" = 5;
        "pm.max_spare_servers" = 20;
        "pm.max_requests" = 500;
        "listen.owner" = config.services.caddy.user;
        "listen.group" = config.services.caddy.group;
      };
    };
  };
  services.caddy = {
    enable = true;
    package = tg-globals.caddy.default-package;
    enableReload = true; # Reload caddy instead of restarting it on config changes
    globalConfig = ''
      auto_https disable_certs  # We use security.acme.certs for this where applicable, so we don't want it to try and get certs
      grace_period 30s # Make sure we're not infinitely waiting for clients on reload
      admin localhost:2019
      metrics
    '';
    virtualHosts = {
      # <https://caddyserver.com/docs/caddyfile/concepts#addresses>
      "tgs.blockmoths.eu.tgstation13.org" = {
        useACMEHost = "tgs.blockmoths.eu.tgstation13.org";
        extraConfig = ''
          encode gzip zstd
          reverse_proxy localhost:${tg-globals.tgs.port} {
            health_uri /health
            health_port ${tg-globals.tgs.port}
          }
        '';
      };
      "s3.tgstation13.org" = {
        useACMEHost = "s3.tgstation13.org";
        extraConfig = ''
          encode gzip zstd
          reverse_proxy unix/${config.services.garage.settings.s3_api.api_bind_addr} {
            health_uri /health
            health_upstream localhost:3903
          }
        '';
      };
      "s3.blockmoths.eu.tgstation13.org" = {
        useACMEHost = "s3.blockmoths.eu.tgstation13.org";
        extraConfig = ''
          encode gzip zstd
          reverse_proxy unix/${config.services.garage.settings.s3_api.api_bind_addr} {
            health_uri /health
            health_upstream localhost:3903
          }
        '';
      };
      "s3-web.tgstation13.org" = {
        useACMEHost = "s3-web.tgstation13.org";
        extraConfig = ''
          encode gzip zstd
          reverse_proxy localhost:3902 {
            health_uri /health
            health_port 3903
          }
        '';
      };
      "s3-web.blockmoths.eu.tgstation13.org" = {
        useACMEHost = "s3-web.blockmoths.eu.tgstation13.org";
        extraConfig = ''
          encode gzip zstd
          reverse_proxy localhost:3902 {
            health_uri /health
            health_port 3903
          }
        '';
      };
      "admin.s3.blockmoths.eu.tgstation13.org" = {
        useACMEHost = "admin.s3.blockmoths.eu.tgstation13.org";
        extraConfig = ''
          encode gzip zstd
          reverse_proxy localhost:3903 {
            health_uri /health
            health_port 3903
          }
        '';
      };
      "http://127.0.0.1:8086, http://localhost:8086" = {
        extraConfig = ''
          file_server
          root * /persist/www
          php_fastcgi unix/${toString config.services.phpfpm.pools.php-caddy.socket} {
            env _GET 127.0.0.1
          }
        '';
      };
    };
  };
}
