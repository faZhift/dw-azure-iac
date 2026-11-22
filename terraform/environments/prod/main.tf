terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # Only for the free-offer SQL databases - see modules/database.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# No explicit credentials: relies on `az login` on whichever machine runs
# this - your PC locally, or the self-hosted agent in CI. See
# docs/01-cicd-setup.md for why.
provider "azurerm" {
  # The flow-log account has shared keys off (identity only), so the
  # provider reaches its data plane with Entra ID, not the account key.
  storage_use_azuread = true

  features {
    # Stated explicitly (these are also the provider defaults) because
    # they're what makes Key Vault soft-delete a non-issue for Terraform:
    # `destroy` purges the vault so its name is freed immediately, and a
    # create that finds a soft-deleted vault of the same name recovers it
    # instead of failing. This vault has purge protection on (owner,
    # 2026-10-13), so a destroy can't purge it: it stays recoverable for
    # its 90-day retention - see terraform/modules/secrets/README.md.
    # (Recovery was off for PR 3, 2026-10-17 to 10-25, while the vault was
    # recreated with that retention.)
    key_vault {
      purge_soft_delete_on_destroy    = true
      recover_soft_deleted_key_vaults = true

      # Matter keys (stage 07, PR 07-7a; prod's from PR 07-7b): a destroyed
      # key stays soft-deleted - purge protection forbids an early purge,
      # and the disposition's 90-day wait is the point (crypto-shredding,
      # STD-CRYPTO section 4). And a key created with a deleted key's name
      # must fail, never quietly recover the deleted key: that would
      # un-shred a disposed matter. In prod-dr too, for parity (it holds no
      # matter keys).
      purge_soft_deleted_keys_on_destroy = false
      recover_soft_deleted_keys          = false
    }

    # Traffic Analytics makes Azure create two resources of its own in
    # this environment's resource group (a data collection endpoint and
    # rule, named NWTA-...). Terraform doesn't manage them, and by default
    # refuses to delete a resource group that still contains anything it
    # doesn't manage - which would make every destroy (teardowns, region
    # moves, DR drills) fail partway, leaving the environment half gone.
    # The trade-off: anything hand-created in these resource groups is
    # deleted with them. They're Terraform-owned - change them only
    # through code.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

# Same sign-in as azurerm: whatever `az login` is using.
provider "azapi" {}

# The burn-down (BD-A, owner 2026-10-31; ADR-0016): prod keeps only the
# public site - its resource group, the App Service plan and the app. The
# networks, the vault, the workspace, the flow logs, the matter account and
# its keys vault, and the SQL database's server-side settings are destroyed
# by this root declaring them no more. The site's frozen content is inside
# its package (W-2), so it needs none of them. The code as it ran is in git
# (main, cae1dbc and before).

locals {
  location       = "westus"
  location_short = "wus"
}

module "workload" {
  source = "../../modules/workload"

  workload_name  = "iaclab"
  environment    = "prod"
  location       = local.location
  location_short = local.location_short
}

# The review app, the public site (stage 07; showcase S-5; wind-down W-2 to
# W-5): F1 since wind-down W-5 - free, the same app and address. Two
# applies, in order (PIR-2026-007): always-on off on B1, then the plan to
# F1, which Azure refuses while the app still has always-on.
module "web" {
  source = "../../modules/web"

  workload_name       = "iaclab"
  environment         = "prod"
  location            = local.location
  location_short      = local.location_short
  resource_group_name = module.workload.resource_group_name
  sku_name            = "F1"
  always_on           = false        # F1 can't have it; off first on B1 (PIR-2026-007)
  data_classification = "restricted" # client matter documents (POL-DATA)

  user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id-iaclab-review-prod-wus" # tier 0 (shared/cicd-wus)

  # Off the network (wind-down W-3): the bundled synthetic matters from
  # memory, and the showcase's final posture and public edition from the
  # package's frozen/ folder (W-2), since no POSTURE_* is set.
  app_settings = {
    STORE = "memory"
    # The showcase (ADR-0015, S-3a): every session a sandbox, the pages
    # marked public. Open to anyone since S-5 (public_access, below).
    SHOWCASE = "on"
  }

  # Showcase S-5 (ADR-0015; owner, 2026-10-29): open to anyone. Close the
  # door: false here (docs/operations.md).
  public_access = true

  # No agent rules (BD-A): the agent VNets are destroyed. The PC agent
  # deploys the app (owner, 2026-11-22), so the deployment site admits the
  # owner's address alone.
  agent_subnet_id  = null
  admin_ip_address = var.admin_ip_address
  scm_admin_access = true
}

# Burn-down BD-D (owner 2026-11-01): Traffic Analytics' own data collection rule and
# endpoint in this group, which Azure created for the flow logs and never
# removed. Terraform never managed them, so deleted by action: the rule
# first, since it names the endpoint. (The platform group's four went with
# that group, in shared/wus.)
resource "azapi_resource_action" "delete_nwta_rule" {
  type        = "Microsoft.Insights/dataCollectionRules@2022-06-01"
  resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Insights/dataCollectionRules/NWTA-00000000-0000-0000-0000-000000000014YGFYKR"
  method      = "DELETE"
}

resource "azapi_resource_action" "delete_nwta_endpoint" {
  type        = "Microsoft.Insights/dataCollectionEndpoints@2022-06-01"
  resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Insights/dataCollectionEndpoints/NWTA-258be41c-925d-4821-a204-33f2fcSCYSZI"
  method      = "DELETE"

  depends_on = [azapi_resource_action.delete_nwta_rule]
}

# Prod's SQL server stays in Azure, out of Terraform (BD-A): since
# 2026-02-17 Azure refuses to delete a server that holds immutable
# long-term backups, and its last Locked one expires 2026-11-23 (W-7).
# Forgotten here, not destroyed; BD-C deletes it after that date. Its
# firewall rules, auditing and diagnostic settings are destroyed now.
removed {
  from = module.database.azurerm_mssql_server.this

  lifecycle {
    destroy = false
  }
}

# The owner's public IPv4 address for the app's allow-admin-pc rule, or
# "none". Set by the pipeline (TF_VAR_admin_ip_address, from the Library
# secret ADMIN_IP_ADDRESS in vg-iaclab-contacts).
variable "admin_ip_address" {
  description = "The owner's IPv4 address, or none."
  type        = string
  sensitive   = true
}
