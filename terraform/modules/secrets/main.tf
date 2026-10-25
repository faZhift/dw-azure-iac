# Secrets: one Key Vault per environment - where per-environment secrets
# and settings (connection strings, passwords) live, so code never has
# to contain them. See terraform/modules/secrets/README.md.

# Whoever is running Terraform right now - you locally, or the pipeline,
# which runs as you via `az login` (see docs/01-cicd-setup.md).
data "azurerm_client_config" "current" {}

# The firewall's owner address (stage 08f): used only when it is an address.
locals {
  firewall_admin_ip       = trimspace(var.admin_ip_address)
  firewall_admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.firewall_admin_ip)))

  # 90 days, the maximum (PR 3, owner 2026-10-17; was 7). Dev and test
  # stay at 7 for one PR: their replacement trigger (below) has to exist
  # before a change can fire it, so PR 3c creates it at 7 and the next PR
  # moves them to 90.
  soft_delete_retention_days = var.purge_protection_enabled ? 90 : 7
}

# Azure sets a vault's soft-delete retention only at creation, but the
# azurerm provider plans a change to it as an in-place update, which Azure
# refuses (found in PR 170's dry run, #20261025.3). This value is the
# vault's replacement trigger instead: a new retention replaces the vault.
# Terraform replaces only when the trigger is UPDATED - creating it fires
# nothing (dry run #20261025.5). Only without purge protection (dev and
# test, purged on destroy, so the name is free at once). With it (prod and
# prod-dr) the input stays null: a replacement would hold the name for the
# whole retention, so there a retention change fails at Azure rather than
# deleting the vault.
resource "terraform_data" "soft_delete_retention" {
  input = var.purge_protection_enabled ? null : local.soft_delete_retention_days
}

resource "azurerm_key_vault" "this" {
  # vault_enabled = false removes the vault (PR 3, 2026-10-17: recreating
  # prod's vaults with 90-day soft-delete retention, which Azure sets only
  # at creation). See variables.tf.
  count = var.vault_enabled ? 1 : 0

  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_189:Public endpoint stays on, restricted by network_acls (stage 08f) to the agent subnets, the owner's PC and trusted Azure services; access is RBAC (Entra ID) only
  #checkov:skip=CKV2_AZURE_32:No private endpoint (about $7.30/month): network_acls admit the agent subnets through free service endpoints (stage 08f)
  #checkov:skip=CKV_AZURE_110:Purge protection is on in prod and prod-dr; off in dev and test (no production data) so they can be torn down and rebuilt at once
  #checkov:skip=CKV_AZURE_42:Soft delete is always on (90-day retention); purge protection is on in prod and prod-dr, off in dev and test, see CKV_AZURE_110
  # Globally unique across ALL of Azure (it becomes
  # https://<name>.vault.azure.net), 3-24 characters.
  name                = "kv-${var.workload_name}-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard" # premium adds HSM (Hardware Security Module)-backed keys - not needed

  # RBAC (Role-Based Access Control), not the legacy access-policy model.
  rbac_authorization_enabled = true

  # Soft-delete is always on in Azure and can't be disabled. 90 days (dev
  # and test: 7 until the next PR): a deleted vault and its secrets stay
  # recoverable for three months. Can't
  # be changed after creation - changing it replaces the vault in dev and
  # test (terraform_data.soft_delete_retention above).
  soft_delete_retention_days = local.soft_delete_retention_days

  # On in prod and prod-dr (owner, 2026-10-13): a deleted production vault
  # can't be purged early, so it stays recoverable for the full retention.
  # Off in dev and test, where a teardown should free the name at once.
  # Once turned on it can NEVER be turned off.
  purge_protection_enabled = var.purge_protection_enabled

  # Reachable over the internet - every request still needs an RBAC role -
  # but from where is limited by network_acls (stage 08f): the two agent
  # subnets (Microsoft.KeyVault service endpoints), the owner's PC and
  # Azure's trusted services. A private endpoint (about $7.30/month each)
  # would add nothing the subnet rules don't already give.
  public_network_access_enabled = true

  network_acls {
    default_action             = var.firewall_default_action
    bypass                     = "AzureServices"
    ip_rules                   = local.firewall_admin_ip_valid ? ["${local.firewall_admin_ip}/32"] : [] # Key Vault stores addresses as /32 ranges
    virtual_network_subnet_ids = var.firewall_subnet_ids
  }

  tags = local.common_tags

  lifecycle {
    replace_triggered_by = [terraform_data.soft_delete_retention]

    # A firewall that admits only the agent subnets would shut tier 0 and
    # every break-glass run out: no Deny without the owner's address.
    precondition {
      condition     = var.firewall_default_action == "Allow" || local.firewall_admin_ip_valid
      error_message = "firewall_default_action is Deny but admin_ip_address (ADMIN_IP_ADDRESS in vg-iaclab-contacts) is not an IPv4 address: the owner's PC - tier 0 and break-glass runs - would be shut out."
    }
  }
}

# Being subscription Owner lets you manage the vault (the control plane)
# but NOT read or write the secrets inside it (the data plane). That
# data-plane role (Key Vault Secrets Officer) is granted in tier 0.
# Stage 08c (owner, 2026-10-10): tier-1 code no longer grants data roles to
# "whoever runs Terraform" - that was the owner while the pipeline ran as the
# owner, and would become the pipeline identity granting itself. The
# pipeline identities' roles AND the owner's existing ones are defined in
# terraform/shared/identity (tier 0). destroy = false: only Terraform's
# record is dropped here; the assignment stays in Azure, adopted by tier 0.
removed {
  from = azurerm_role_assignment.secrets_officer

  lifecycle {
    destroy = false
  }
}

# Application secrets (roadmap R2: the DR region must resume with NO
# missing workflows). Each declared secret is written with value_wo, a
# WRITE-ONLY argument: Key Vault gets the value, Terraform's state and
# plan never do. Because Terraform can't see the value, it can't tell
# when it changed - value_wo_version is what triggers a rewrite. A
# declared secret with no value fails the plan (the lookup below has no
# fallback), and the pipeline checks the same thing earlier with a
# clearer message.
resource "azurerm_key_vault_secret" "declared" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_41:Rotation is by pull request (a version bump); a hard expiry would silently break whatever uses it
  for_each = var.vault_enabled ? var.declared_secrets : {}

  name             = each.key
  key_vault_id     = azurerm_key_vault.this[0].id
  value_wo         = var.secret_values[each.key]
  value_wo_version = each.value.version
  content_type     = each.value.description

  # The data-plane role must already exist: on a fresh build, apply
  # terraform/shared/identity (tier 0) for the new vault first.
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  count = var.vault_enabled ? 1 : 0

  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_key_vault.this[0].id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "AuditEvent" # every operation: who, what, when, from where
  }

  # Azure Policy's verdicts on the vault's secrets (e.g. "secrets should
  # have an expiration date"). Small, and HITRUST's diagnostic check
  # (7f89b1eb) fails a vault with any category off (owner, 2026-10-14).
  enabled_log {
    category = "AzurePolicyEvaluationDetails"
  }
}

locals {
  common_tags = {
    workload    = var.workload_name
    environment = var.environment
    managedBy   = "terraform"
    repo        = "azure-iac-lab"
    # POL-DATA class, set per environment (audited by Azure Policy).
    data_classification = var.data_classification
  }
}

# The vault and its diagnostic setting gained a count (vault_enabled, PR 3a):
# the same objects, now at index 0 - nothing in Azure changes.
moved {
  from = azurerm_key_vault.this
  to   = azurerm_key_vault.this[0]
}

moved {
  from = azurerm_monitor_diagnostic_setting.key_vault
  to   = azurerm_monitor_diagnostic_setting.key_vault[0]
}
