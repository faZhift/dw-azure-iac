# Canada Central shared infrastructure: the Canada Central copy of the
# compliance evidence store and the region's write-once archive (the
# Network Watcher went in burn-down BD-D, 2026-11-01). One of four "shared" roots - see
# terraform/shared/README.md. Touches only Canada Central.
# Changed only through pull requests.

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
  features {}

  # The evidence account (module "evidence") has shared-key access
  # switched off, so anything Terraform does in its data plane (checking
  # the blob service, creating the container) must use Microsoft Entra
  # ID too - by default the provider uses the account key and fails with
  # KeyBasedAuthenticationNotPermitted (build 120). Same as
  # terraform/shared/state.
  storage_use_azuread = true
}

# Burn-down BD-D (owner 2026-11-01): the Network Watcher and its group are destroyed by
# this root declaring them no more - they served only the flow logs.

# ---------------------------------------------------------------------
# Compliance evidence store, Canada Central copy (roadmap C3; module
# terraform/modules/evidence). The pipeline uploads every deploy's
# evidence snapshot here and to the West US copy; auditors get a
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
  location            = "canadacentral"
  location_short      = "cnc"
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
# Write-once archive, Canada Central (module terraform/modules/archive; owner
# 2026-10-16). Receives this region's diagnostic logs and the state
# copies from PR 2b on; 365-day immutability, Locked since PR 2c
# (Unlocked from 2026-10-16 to 10-25).
# ---------------------------------------------------------------------

module "archive" {
  source = "../../modules/archive"

  workload_name       = "iaclab"
  location            = "canadacentral"
  location_short      = "cnc"
  storage_delete_lock = local.storage_delete_locks

  firewall_default_action = local.firewall_default_action
  firewall_subnet_ids     = [] # BD-A: no subnets - the owner's address and trusted services only
  admin_ip_address        = var.admin_ip_address
}

output "archive_storage_account_id" {
  value = module.archive.storage_account_id
}

# Stage 08d (owner, 2026-10-11, option A): the pipeline's runners - pool,
# identity, Dev Center and project - moved to tier 0, terraform/shared/cicd-cnc,
# which runs only on the owner's PC agent: the identity that deploys must
# not be able to change who it is or where it runs. destroy = false: this
# root only forgets them; shared/cicd-cnc imports the same resources, so
# nothing changes in Azure.
removed {
  from = module.agent_pool

  lifecycle {
    destroy = false
  }
}
