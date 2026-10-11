# Secrets: one Key Vault per environment - where per-environment secrets
# and settings (connection strings, passwords) live, so code never has
# to contain them. See terraform/modules/secrets/README.md.

# Whoever is running Terraform right now - you locally, or the pipeline,
# which runs as you via `az login` (see docs/01-cicd-setup.md).
data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "this" {
  # Checkov findings accepted after review (owner, 2026-10-06; docs/01-cicd-setup.md, IaC scanning):
  #checkov:skip=CKV_AZURE_189:Public endpoint needed: the pipeline agent is outside Azure; access is RBAC (Entra ID) only
  #checkov:skip=CKV_AZURE_109:No firewall rules: the agent's home IP changes; access is RBAC (Entra ID) only
  #checkov:skip=CKV2_AZURE_32:No private endpoint (about $7.30/month) - the agent outside Azure could not reach it
  #checkov:skip=CKV_AZURE_110:Purge protection off on purpose: DR rebuilds must destroy and recreate vaults at once (see this module)
  #checkov:skip=CKV_AZURE_42:Soft delete is on (Azure default, 90 days); only purge protection is off, see CKV_AZURE_110
  # Globally unique across ALL of Azure (it becomes
  # https://<name>.vault.azure.net), 3-24 characters.
  name                = "kv-${var.workload_name}-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard" # premium adds HSM (Hardware Security Module)-backed keys - not needed

  # RBAC (Role-Based Access Control), not the legacy access-policy model.
  rbac_authorization_enabled = true

  # Soft-delete is always on in Azure and can't be disabled. 7 days is the
  # minimum, keeping the "name is reserved after deletion" window short.
  # Can't be changed after creation.
  soft_delete_retention_days = 7

  # OFF on purpose, in every environment including prod. Once turned on it
  # can NEVER be turned off, and it blocks purging a deleted vault early -
  # which would make lab teardowns painful. A real production vault would
  # have this on.
  purge_protection_enabled = false

  # Reachable over the internet, but every request still needs an RBAC
  # role. Locking it to a private network needs a private endpoint
  # (a paid resource) - revisited in the data stage.
  public_network_access_enabled = true

  tags = local.common_tags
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
  for_each = var.declared_secrets

  name             = each.key
  key_vault_id     = azurerm_key_vault.this.id
  value_wo         = var.secret_values[each.key]
  value_wo_version = each.value.version
  content_type     = each.value.description

  # The data-plane role must already exist: on a fresh build, apply
  # terraform/shared/identity (tier 0) for the new vault first.
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AuditEvent" # every operation: who, what, when, from where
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
