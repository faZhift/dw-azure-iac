# Matter keys (stage 07, ADR-0014): one environment's keys-only Key Vault,
# in its own resource group, for the matter storage account's customer-
# managed keys (one key per matter, an encryption scope per container -
# added by the matter storage PRs). Destroying a matter destroys its key: every copy of
# the matter becomes unreadable at once (crypto-shredding).
#
# Why a vault of its own (owner, 2026-10-17, decision D9): keys can't be
# moved between vaults, only re-wrapped under new keys; keys and secrets
# need different roles; and the secrets vaults' tier-0 grants sit on their
# resource groups, which must keep holding exactly one vault each.
#
# Identities and roles are tier 0 (terraform/shared/identity, PR 07-4):
# the pipeline identities can neither grant roles nor create or attach
# user-assigned identities (deployer_excluded_actions), so the matter
# storage account's identity, id-iaclab-matter-<env>-wus, is created there,
# with its Key Vault Crypto Service Encryption User role and the pipeline
# identities' Key Vault Crypto Officer, both on this resource group.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

data "azurerm_client_config" "current" {}

locals {
  firewall_admin_ip       = trimspace(var.admin_ip_address)
  firewall_admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.firewall_admin_ip)))

  tags = {
    workload            = var.workload_name
    environment         = var.environment
    purpose             = "matter-keys"
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    data_classification = "restricted" # POL-DATA class: the keys to every matter's documents
  }
}

resource "azurerm_resource_group" "keys" {
  name     = "rg-${var.workload_name}-keys-${var.environment}-${var.location_short}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_key_vault" "keys" {
  # Checkov findings accepted after review (as for the secrets vaults, owner 2026-10-06):
  #checkov:skip=CKV_AZURE_189:Public endpoint stays on, restricted by network_acls to the agent subnets, the owner's PC and trusted Azure services (Azure Storage reaches the keys as one); access is RBAC (Entra ID) only
  #checkov:skip=CKV2_AZURE_32:No private endpoint (about $7.30/month): network_acls admit the agent subnets through free service endpoints
  # Globally unique (https://<name>.vault.azure.net), 3-24 characters:
  # kv-iaclab-keys-prod-wus is 23.
  name                = "kv-${var.workload_name}-keys-${var.environment}-${var.location_short}"
  resource_group_name = azurerm_resource_group.keys.name
  location            = azurerm_resource_group.keys.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard" # software-protected RSA keys (decision D10); premium only for HSM-protected keys

  rbac_authorization_enabled = true

  # Secure from creation, in EVERY environment (both settable only once):
  # Azure Storage refuses a customer-managed key from a vault without purge
  # protection, and 90 days is the longest a deleted key - a matter's only
  # way back - stays recoverable. Not even the owner can purge it sooner.
  # The cost: a deleted vault's name stays taken for 90 days, which is why
  # these names were approved before the first apply.
  soft_delete_retention_days = 90
  purge_protection_enabled   = true

  public_network_access_enabled = true

  network_acls {
    default_action             = var.firewall_default_action
    bypass                     = "AzureServices" # Azure Storage, unwrapping each matter's key
    ip_rules                   = local.firewall_admin_ip_valid ? ["${local.firewall_admin_ip}/32"] : []
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.firewall_admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "keys" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_key_vault.keys.id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  # Every key operation - create, rotate, Azure Storage's wrap and unwrap,
  # delete - with who and from where. A matter's destruction certificate
  # hashes its key-deletion records.
  enabled_log {
    category = "AuditEvent"
  }

  # All categories on every vault (HITRUST diagnostic check 7f89b1eb,
  # owner 2026-10-14): Azure Policy's verdicts on the keys.
  enabled_log {
    category = "AzurePolicyEvaluationDetails"
  }
}

# The lock (lifted only by PR, which pauses for the owner's manual
# verification): purge protection already keeps a deleted vault
# recoverable; the lock stops the deletion itself. Deleting a key is a
# data-plane operation the lock does not cover: that is a disposition PR's
# job, behind the same gate.
resource "azurerm_management_lock" "keys" {
  count = var.delete_locks ? 1 : 0

  name       = "lock-${var.workload_name}-cannotdelete"
  scope      = azurerm_key_vault.keys.id
  lock_level = "CanNotDelete"
  notes      = "Matter keys (crypto-shredding: deleting this vault destroys every matter). Lift only by PR (delete_locks in this environment's main.tf)."

  depends_on = [azurerm_monitor_diagnostic_setting.keys]
}
