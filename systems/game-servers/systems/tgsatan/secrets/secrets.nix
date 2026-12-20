let
  users = import ../../../../../modules/ssh_keys_by_group.nix {};
  inherit (import ../../../../../modules/ssh_keys_systems.nix) tgsatan;
  final = users ++ [tgsatan];
in {
  ## Restic
  "restic-env.age".publicKeys = final;
  "restic-key.age".publicKeys = final;
  # TGS
  "tgs.age".publicKeys = final;
  # Cloudflared tunnel credentials file
  # Run "cloudflared tunnel create --cred-file cred.json tgsatan" after logging in to generate in cred.json
  # NAME MUST MATCH HOSTNAME
  "cloudflared.age".publicKeys = final;
  # Tgstation website api key
  "tgstation-web-apikey.age".publicKeys = final;
  # AWS Route 53 DNS-01
  "aws_credentials.age".publicKeys = final;
  # Atticd
  "attic.age".publicKeys = final;
  # Grafana
  "grafana_db.age".publicKeys = final;
  "grafana_smtp.age".publicKeys = final;
  "grafana_admin.age".publicKeys = final;
  "tgmc-raw-logs-oidc-reverse-proxy.age".publicKeys = final;
  # tgtts, the token the games send in their Authorization header
  "tgtts-token.age".publicKeys = final;
  # Superset, as SUPERSET_SECRET_KEY, TG_OAUTH_CLIENT_ID and TG_OAUTH_CLIENT_SECRET lines
  "superset.age".publicKeys = final;
}
