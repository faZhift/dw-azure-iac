# Prod's fixed database address: the Azure SQL DNS alias
# sqlalias-iaclab-prod.database.windows.net, and which server it points
# at. One of the "shared" roots - see terraform/shared/README.md.
# Changed only through pull requests.
#
# WHY ITS OWN ROOT, AND WHY azapi ACTIONS (not azurerm_mssql_server_dns_alias):
# - Terraform has no resource that MOVES an alias between servers; Azure
#   does it with an "acquire" call made on the new server.
# - A normal resource is re-read on every plan. After a failover the
#   alias no longer sits under the West US server, so a normal resource
#   in prod's root would try to recreate it - and planning it would need
#   West US to be up.
# - azapi_resource_action only calls Azure when it's created, changed or
#   (with when = "destroy") removed, and never reads anything back. So
#   planning this root contacts no region: a failover PR can run while
#   West US is down, a failback PR while Canada Central is down.
# The trade-off: Terraform can't notice if someone moves the alias by
# hand. The only authoritative check is a DNS lookup:
#   nslookup sqlalias-iaclab-prod.database.windows.net

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# No credentials block: uses whatever `az` is signed in as (you, locally,
# or the pipeline agent, which is signed in as you).
provider "azapi" {}

locals {
  alias_name = "sqlalias-iaclab-prod"
  alias_type = "Microsoft.Sql/servers/dnsAliases@2023-08-01"

  # The two servers the alias can point at. Plain ID strings, not data
  # sources, so nothing here is read at plan time.
  prod_server_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Sql/servers/sql-iaclab-prod-wus"
  dr_server_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.Sql/servers/sql-iaclab-prod-cnc"

  # THE ADDRESS SWITCH. false: the alias points at prod's server in West
  # US (normal). true: it points at the Disaster Recovery server in Canada
  # Central - set this in a real failover, in the same PR as dr_mode =
  # "failover" in environments/prod-dr (docs/03-dr-runbook.md). Setting
  # it back to false moves the alias back to
  # West US (failback). Never set it for a drill - that would send real
  # clients to the drill's copy. Clients see the change within about 2
  # minutes.
  point_prod_alias_at_dr_server = false
}

# 1. Create the alias on prod's server (West US). Runs once, when this
#    root is first applied; PUT is create-or-leave-as-is.
resource "azapi_resource_action" "create_alias_on_prod_server" {
  type        = local.alias_type
  resource_id = "${local.prod_server_id}/dnsAliases/${local.alias_name}"
  method      = "PUT"
  body        = {}
}

# 2. Failover: when the switch turns ON, the DR server acquires the alias
#    from prod's server.
resource "azapi_resource_action" "move_alias_to_dr_server" {
  count = local.point_prod_alias_at_dr_server ? 1 : 0

  type        = local.alias_type
  resource_id = "${local.dr_server_id}/dnsAliases/${local.alias_name}"
  action      = "acquire"
  body = {
    oldServerDnsAliasId = "${local.prod_server_id}/dnsAliases/${local.alias_name}"
  }

  depends_on = [azapi_resource_action.create_alias_on_prod_server]
}

# 3. Failback: created together with step 2 but does nothing then
#    (when = "destroy"). When the switch turns back OFF, Terraform removes
#    it, and THAT runs the action: prod's server acquires the alias back
#    from the DR server.
resource "azapi_resource_action" "move_alias_back_to_prod_server" {
  count = local.point_prod_alias_at_dr_server ? 1 : 0

  when        = "destroy"
  type        = local.alias_type
  resource_id = "${local.prod_server_id}/dnsAliases/${local.alias_name}"
  action      = "acquire"
  body = {
    oldServerDnsAliasId = "${local.dr_server_id}/dnsAliases/${local.alias_name}"
  }

  depends_on = [azapi_resource_action.create_alias_on_prod_server]
}

output "prod_alias_fqdn" {
  description = "Prod's fixed database address - what every client and prod's sql-connection-string use."
  value       = "${local.alias_name}.database.windows.net"
}

output "prod_alias_points_at" {
  description = "Which server the alias should point at, per this configuration."
  value       = local.point_prod_alias_at_dr_server ? "sql-iaclab-prod-cnc (Canada Central, DR)" : "sql-iaclab-prod-wus (West US, prod)"
}

# Read by the pipeline after Apply Shared SQL Alias, to check the alias
# really points there (docs/03-dr-runbook.md).
output "prod_alias_target_server" {
  value = local.point_prod_alias_at_dr_server ? "sql-iaclab-prod-cnc" : "sql-iaclab-prod-wus"
}
