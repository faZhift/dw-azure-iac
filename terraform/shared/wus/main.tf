# West US shared infrastructure: the West US copy of the compliance
# evidence store and the region's write-once archive (the Network Watcher
# and the platform log workspace went in burn-down BD-D, 2026-11-01). One of four
# "shared" roots - see terraform/shared/README.md. Touches only West US,
# so an outage in another region never blocks it, and it never blocks
# anything outside West US. Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# No credentials block: uses whatever `az` is signed in as (you, locally,
# or the pipeline agent, which is signed in as you).
provider "azurerm" {
  features {
    # Burn-down BD-D (owner 2026-11-01): the platform group still held Traffic Analytics'
    # own data collection rules and endpoints, which Terraform never
    # managed; deleting the group takes them with it.
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }

  # The evidence account (module "evidence") has shared-key access
  # switched off, so anything Terraform does in its data plane (checking
  # the blob service, creating the container) must use Microsoft Entra
  # ID too - by default the provider uses the account key and fails with
  # KeyBasedAuthenticationNotPermitted (build 120). Same as
  # terraform/shared/state.
  storage_use_azuread = true
}

# Burn-down BD-D (owner 2026-11-01): the Network Watcher (it served only the flow logs,
# all destroyed) and the platform log workspace - with its group and its
# own audit setting - are destroyed by this root declaring them no more.
# The site needs neither. The code as it ran is in git (main before BD-D).

# ---------------------------------------------------------------------
# Compliance evidence store, West US copy (roadmap C3; module
# terraform/modules/evidence). The pipeline uploads every deploy's
# evidence snapshot here and to the Canada Central copy; auditors get a
# time-limited read-only link (scripts/New-AuditorLink.ps1).
# ---------------------------------------------------------------------

locals {
  # Off since the burn-down (BD-B, owner 2026-10-31): a CanNotDelete lock
  # refuses deleting role assignments under it, so tier 0 could not remove
  # the destroyed pipeline identities' grants (#20261031.9, ScopeLocked).
  # The data stays protected: its write-once immutability is Locked, and
  # Azure refuses to delete the account early either way.
  storage_delete_locks = false
}

module "evidence" {
  source = "../../modules/evidence"


  workload_name       = "iaclab"
  location            = "westus"
  location_short      = "wus"
  storage_delete_lock = local.storage_delete_locks

  firewall_default_action = local.firewall_default_action # stage 08f
  firewall_subnet_ids     = []                            # BD-A: no subnets - the owner's address and trusted services only
  admin_ip_address        = var.admin_ip_address
  auditor_ip_addresses    = var.auditor_ip_addresses
}

output "evidence_url" {
  value = module.evidence.evidence_url
}

# ---------------------------------------------------------------------
# Write-once archive, West US (module terraform/modules/archive; owner
# 2026-10-16). Receives this region's diagnostic logs and the state
# copies from PR 2b on; 365-day immutability, Locked since PR 2c
# (Unlocked from 2026-10-16 to 10-25).
# ---------------------------------------------------------------------

module "archive" {
  source = "../../modules/archive"

  workload_name       = "iaclab"
  location            = "westus"
  location_short      = "wus"
  storage_delete_lock = local.storage_delete_locks

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = [] # BD-A: no subnets - the owner's address and trusted services only
  admin_ip_address        = var.admin_ip_address
}

output "archive_storage_account_id" {
  value = module.archive.storage_account_id
}

# Stage 08d (owner, 2026-10-11, option A): the pipeline's runners - pool,
# identity - moved to tier 0, terraform/shared/cicd-wus,
# which runs only on the owner's PC agent: the identity that deploys must
# not be able to change who it is or where it runs. destroy = false: this
# root only forgets them; shared/cicd-wus imports the same resources, so
# nothing changes in Azure.
removed {
  from = module.agent_pool

  lifecycle {
    destroy = false
  }
}
