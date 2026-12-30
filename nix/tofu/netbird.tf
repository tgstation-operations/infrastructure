data "netbird_peer" "this" {
  for_each = toset(["atlanta", "blockmoths", "bratwurst", "chicago", "dachshund", "dallas", "grob", "knipp", "lemon", "prospekt", "statbus", "tgsatan", "vinthill", "vpn", "warsaw", "wiggle"])
  name     = each.key
}

data "netbird_group" "all" {
  name = "All"
}

# People's Authentik groups arrive in the groups claim of the tokens Dex issues.
# The sync fills only groups it created itself, never one made here under the
# same name, so a policy names a synced group through a data source:
# https://github.com/netbirdio/netbird/blob/v0.81.2/management/server/account.go#L197
resource "netbird_account_settings" "this" {
  jwt_groups_enabled    = true
  jwt_groups_claim_name = "groups"
}

# Authentik's net-bird provider adds each person's ancestor groups to the claim,
# so everyone tgstation-server admits carries Base Webpanel Access.
data "netbird_group" "authentik" {
  for_each = toset(["authentik Admins", "Base Webpanel Access", "TG Webpanel Access", "TGS Operator"])
  name     = each.key
}

locals {
  # Every host joins one of these through its setup key, and people's devices
  # join none of them.
  hosts = [netbird_group.backend.id, netbird_group.relay.id, netbird_group.staging.id]
}

resource "netbird_group" "attic_enjoyer" {
  name = "Attic Enjoyer"
}

resource "netbird_group" "backend" {
  name = "Backend"
  peers = [
    data.netbird_peer.this["vpn"].id,
    data.netbird_peer.this["lemon"].id,
    data.netbird_peer.this["blockmoths"].id,
    data.netbird_peer.this["tgsatan"].id,
    data.netbird_peer.this["statbus"].id,
  ]
}

resource "netbird_group" "blockmoths_egress" {
  name = "Blockmoths Egress"
  peers = [
    data.netbird_peer.this["blockmoths"].id,
  ]
}

resource "netbird_group" "ci" {
  name = "CI"
}

resource "netbird_group" "eu_relay" {
  name = "EU Relay"
  peers = [
    data.netbird_peer.this["bratwurst"].id,
    data.netbird_peer.this["dachshund"].id,
    data.netbird_peer.this["knipp"].id,
  ]
}

resource "netbird_group" "game_server" {
  name = "Game Server"
  peers = [
    data.netbird_peer.this["blockmoths"].id,
    data.netbird_peer.this["tgsatan"].id,
  ]
}

resource "netbird_group" "maria_garage_cluster" {
  name = "Maria/Garage Cluster"
  peers = [
    data.netbird_peer.this["blockmoths"].id,
    data.netbird_peer.this["tgsatan"].id,
    data.netbird_peer.this["statbus"].id,
  ]
}

# The owner's local login carries no groups to sync, so its devices are held
# here by hand. Authentik admins reach the same access through authentik Admins.
resource "netbird_group" "operator" {
  name = "Operator"
  peers = [
    data.netbird_peer.this["grob"].id,
    data.netbird_peer.this["prospekt"].id,
  ]
}

resource "netbird_group" "relay" {
  name = "Relay"
  peers = [
    data.netbird_peer.this["lemon"].id,
    data.netbird_peer.this["dallas"].id,
    data.netbird_peer.this["atlanta"].id,
    data.netbird_peer.this["chicago"].id,
    data.netbird_peer.this["bratwurst"].id,
    data.netbird_peer.this["dachshund"].id,
    data.netbird_peer.this["knipp"].id,
    data.netbird_peer.this["vinthill"].id,
  ]
}

resource "netbird_group" "staging" {
  name = "Staging"
  peers = [
    data.netbird_peer.this["warsaw"].id,
    data.netbird_peer.this["wiggle"].id,
  ]
}

resource "netbird_group" "staging_egress" {
  name = "Staging Egress"
  peers = [
    data.netbird_peer.this["wiggle"].id,
  ]
}

resource "netbird_group" "tgsatan_egress" {
  name = "TGSatan Egress"
  peers = [
    data.netbird_peer.this["tgsatan"].id,
  ]
}

resource "netbird_group" "tgs_swarm" {
  name = "TGS Swarm"
  peers = [
    data.netbird_peer.this["wiggle"].id,
    data.netbird_peer.this["blockmoths"].id,
    data.netbird_peer.this["tgsatan"].id,
  ]
}

resource "netbird_group" "us_relay" {
  name = "US Relay"
  peers = [
    data.netbird_peer.this["lemon"].id,
    data.netbird_peer.this["dallas"].id,
    data.netbird_peer.this["atlanta"].id,
    data.netbird_peer.this["chicago"].id,
    data.netbird_peer.this["vinthill"].id,
  ]
}

resource "netbird_policy" "all_hosts_to_atticd" {
  name    = "All Hosts to Atticd"
  enabled = true

  rule {
    name                 = "All Hosts to Atticd"
    action               = "accept"
    protocol             = "tcp"
    bidirectional        = false
    enabled              = true
    ports                = ["443"]
    sources              = local.hosts
    destination_resource = { type = "peer", id = data.netbird_peer.this["tgsatan"].id }
  }
}

resource "netbird_policy" "ci_to_attic" {
  name    = "CI to Attic"
  enabled = true

  rule {
    name                 = "CI to Attic"
    action               = "accept"
    protocol             = "tcp"
    bidirectional        = false
    enabled              = true
    ports                = ["80", "443"]
    sources              = [netbird_group.ci.id, netbird_group.attic_enjoyer.id]
    destination_resource = { type = "peer", id = data.netbird_peer.this["tgsatan"].id }
  }
}

resource "netbird_policy" "deploy_from_ci" {
  name    = "Deploy from CI"
  enabled = true

  rule {
    name          = "Deploy from CI"
    action        = "accept"
    protocol      = "tcp"
    bidirectional = false
    enabled       = true
    ports         = ["22"]
    sources       = [netbird_group.ci.id]
    destinations  = local.hosts
  }
}

resource "netbird_policy" "lemon_forums_database" {
  name    = "Lemon Forums Database"
  enabled = true

  rule {
    name                 = "Lemon Forums Database"
    action               = "accept"
    protocol             = "tcp"
    bidirectional        = false
    enabled              = true
    ports                = ["3306"]
    source_resource      = { type = "peer", id = data.netbird_peer.this["lemon"].id }
    destination_resource = { type = "peer", id = data.netbird_peer.this["tgsatan"].id }
  }
}

resource "netbird_policy" "lemon_game_server_status_scraping" {
  name    = "Lemon Game Server Status Scraping"
  enabled = true

  rule {
    name            = "Lemon Game Server Status Scraping"
    action          = "accept"
    protocol        = "tcp"
    bidirectional   = false
    enabled         = true
    ports           = ["1337", "1447", "1887", "3336", "5337", "7337", "7777"]
    source_resource = { type = "peer", id = data.netbird_peer.this["lemon"].id }
    destinations    = [netbird_group.game_server.id]
  }
}

resource "netbird_policy" "maria_garage_cluster" {
  name    = "Maria/Garage Cluster"
  enabled = true

  rule {
    name          = "Maria/Garage Cluster"
    action        = "accept"
    protocol      = "tcp"
    bidirectional = true
    enabled       = true
    ports         = ["3901", "3306"]
    sources       = [netbird_group.maria_garage_cluster.id]
    destinations  = [netbird_group.maria_garage_cluster.id]
  }
}

resource "netbird_policy" "operator_access" {
  name    = "Operator Access"
  enabled = true

  rule {
    name          = "Operator Access"
    action        = "accept"
    protocol      = "all"
    bidirectional = false
    enabled       = true
    sources       = [netbird_group.operator.id, data.netbird_group.authentik["authentik Admins"].id]
    destinations  = [data.netbird_group.all.id]
  }
}

resource "netbird_policy" "relay_game_server_game_traffic" {
  name    = "Relay => Game Server Game Traffic"
  enabled = true

  rule {
    name          = "Relay => Game Server Game Traffic"
    action        = "accept"
    protocol      = "tcp"
    bidirectional = false
    enabled       = true
    ports         = ["11337", "11447", "11887", "13336", "15337", "17337", "17777", "18085"]
    sources       = [netbird_group.relay.id]
    destinations  = [netbird_group.game_server.id]
  }
}

# Tailscale gave staging to tg's keyholders and the operators alone.
resource "netbird_policy" "staging_webpanel" {
  name    = "Staging Webpanel"
  enabled = true

  rule {
    name          = "Staging Webpanel"
    action        = "accept"
    protocol      = "tcp"
    bidirectional = false
    enabled       = true
    ports         = ["80", "443"]
    sources       = [data.netbird_group.authentik["TG Webpanel Access"].id, data.netbird_group.authentik["TGS Operator"].id]
    destinations  = [netbird_group.staging.id]
  }
}

resource "netbird_policy" "tgs_swarm" {
  name    = "TGS Swarm"
  enabled = true

  rule {
    name          = "TGS Swarm"
    action        = "accept"
    protocol      = "tcp"
    bidirectional = true
    enabled       = true
    ports         = ["5000"]
    sources       = [netbird_group.tgs_swarm.id]
    destinations  = [netbird_group.tgs_swarm.id]
  }
}

resource "netbird_policy" "tgs_swarm_database" {
  name    = "TGS Swarm Database"
  enabled = true

  rule {
    name                 = "TGS Swarm Database"
    action               = "accept"
    protocol             = "tcp"
    bidirectional        = false
    enabled              = true
    ports                = ["3306"]
    sources              = [netbird_group.tgs_swarm.id]
    destination_resource = { type = "peer", id = data.netbird_peer.this["tgsatan"].id }
  }
}

resource "netbird_policy" "tgs_swarm_tts" {
  name    = "TGS Swarm TTS"
  enabled = true

  rule {
    name                 = "TGS Swarm TTS"
    action               = "accept"
    protocol             = "tcp"
    bidirectional        = false
    enabled              = true
    ports                = ["5011"]
    sources              = [netbird_group.tgs_swarm.id]
    destination_resource = { type = "peer", id = data.netbird_peer.this["tgsatan"].id }
  }
}

resource "netbird_policy" "tgsatan_prometheus_scrapers" {
  name    = "TGSatan Prometheus Scrapers"
  enabled = true

  rule {
    name            = "TGSatan Prometheus Scrapers"
    action          = "accept"
    protocol        = "tcp"
    bidirectional   = false
    enabled         = true
    ports           = ["5001", "5004", "8405", "9100", "9558"]
    source_resource = { type = "peer", id = data.netbird_peer.this["tgsatan"].id }
    destinations    = local.hosts
  }
}

resource "netbird_policy" "warsaw_wiggle_game_traffic" {
  name    = "Warsaw => Wiggle Game Traffic"
  enabled = true

  rule {
    name                 = "Warsaw => Wiggle Game Traffic"
    action               = "accept"
    protocol             = "tcp"
    bidirectional        = false
    enabled              = true
    ports                = ["8085", "8989", "18085", "18989"]
    source_resource      = { type = "peer", id = data.netbird_peer.this["warsaw"].id }
    destination_resource = { type = "peer", id = data.netbird_peer.this["wiggle"].id }
  }
}

resource "netbird_policy" "webpanel" {
  name    = "Webpanel"
  enabled = true

  rule {
    name          = "Webpanel"
    action        = "accept"
    protocol      = "tcp"
    bidirectional = false
    enabled       = true
    ports         = ["80", "443"]
    sources       = [data.netbird_group.authentik["Base Webpanel Access"].id]
    destinations  = [netbird_group.game_server.id]
  }
}

resource "netbird_setup_key" "agenix_key" {
  name        = "Agenix Key"
  type        = "reusable"
  ephemeral   = false
  auto_groups = [netbird_group.backend.id]

  lifecycle {
    # A new key would orphan the copy the hosts or CI enrol with.
    prevent_destroy = true
  }
}

resource "netbird_setup_key" "ci_attic_only" {
  name        = "CI Attic Only"
  type        = "reusable"
  ephemeral   = true
  auto_groups = [netbird_group.attic_enjoyer.id]

  lifecycle {
    # A new key would orphan the copy the hosts or CI enrol with.
    prevent_destroy = true
  }
}

resource "netbird_setup_key" "ci_deployment_key" {
  name        = "CI Deployment Key"
  type        = "reusable"
  ephemeral   = true
  auto_groups = [netbird_group.ci.id]

  lifecycle {
    # A new key would orphan the copy the hosts or CI enrol with.
    prevent_destroy = true
  }
}

resource "netbird_setup_key" "relay_key" {
  name        = "Relay Key"
  type        = "reusable"
  ephemeral   = false
  auto_groups = [netbird_group.relay.id]

  lifecycle {
    # A new key would orphan the copy the hosts or CI enrol with.
    prevent_destroy = true
  }
}

resource "netbird_setup_key" "staging_key" {
  name        = "Staging Key"
  type        = "reusable"
  ephemeral   = false
  auto_groups = [netbird_group.staging.id]

  lifecycle {
    # A new key would orphan the copy the hosts or CI enrol with.
    prevent_destroy = true
  }
}

resource "netbird_network" "blockmoths_egress" {
  name = "Blockmoths Egress"
}

resource "netbird_network_router" "blockmoths_egress" {
  network_id  = netbird_network.blockmoths_egress.id
  peer_groups = [netbird_group.eu_relay.id]
  masquerade  = true
  metric      = 9999
  enabled     = true
}

resource "netbird_network" "tgsatan_egress" {
  name = "TGSatan Egress"
}

resource "netbird_network_router" "tgsatan_egress" {
  network_id  = netbird_network.tgsatan_egress.id
  peer_groups = [netbird_group.us_relay.id]
  masquerade  = true
  metric      = 9999
  enabled     = true
}

# An exit node: the peers in its groups send everything without a more
# specific route through warsaw.
resource "netbird_route" "staging_egress" {
  network_id = "Staging Egress"
  network    = "0.0.0.0/0"
  peer       = data.netbird_peer.this["warsaw"].id
  groups     = [netbird_group.staging_egress.id]
  masquerade = true
  metric     = 9999
  enabled    = true
}

# knipp was blockmoths' tailscale exit node, and egress through it keeps terry's
# address on the hub. bratwurst takes over while knipp is down.
resource "netbird_route" "blockmoths_egress_knipp" {
  network_id = "Blockmoths Egress"
  network    = "0.0.0.0/0"
  peer       = data.netbird_peer.this["knipp"].id
  groups     = [netbird_group.blockmoths_egress.id]
  masquerade = true
  metric     = 100
  enabled    = true
}

resource "netbird_route" "blockmoths_egress_bratwurst" {
  network_id = "Blockmoths Egress"
  network    = "0.0.0.0/0"
  peer       = data.netbird_peer.this["bratwurst"].id
  groups     = [netbird_group.blockmoths_egress.id]
  masquerade = true
  metric     = 200
  enabled    = true
}

# vinthill carries tgsatan's egress, and with it the address the hub lists for
# tgsatan's games. lemon, tgsatan's tailscale exit node before, takes over
# while vinthill is down.
resource "netbird_route" "tgsatan_egress_vinthill" {
  network_id = "TGSatan Egress"
  network    = "0.0.0.0/0"
  peer       = data.netbird_peer.this["vinthill"].id
  groups     = [netbird_group.tgsatan_egress.id]
  masquerade = true
  metric     = 100
  enabled    = true
}

moved {
  from = netbird_route.tgsatan_egress_chicago
  to   = netbird_route.tgsatan_egress_vinthill
}

resource "netbird_route" "tgsatan_egress_lemon" {
  network_id = "TGSatan Egress"
  network    = "0.0.0.0/0"
  peer       = data.netbird_peer.this["lemon"].id
  groups     = [netbird_group.tgsatan_egress.id]
  masquerade = true
  metric     = 200
  enabled    = true
}
