# ---------------------------------------------------------------------
# Deny guardrails (preventive controls; owner's decision 2026-10-08).
# Everything else in Azure Policy here only REPORTS (the pa-iaclab-audit-*
# assignments). These rules BLOCK: Azure Resource Manager refuses any
# create or update that breaks one, whoever sends it - this pipeline, the
# portal or the CLI. A Terraform apply that would break one fails at that
# resource with a RequestDisallowedByPolicy error naming the policy.
#
# Every rule was checked against the live resources first (2026-10-08):
# all 9 storage accounts, 4 SQL servers and 4 Key Vaults already comply,
# so nothing existing is affected - the guardrails stop future mistakes.
#
#   G1 Storage  - no anonymous (public) blob access; HTTPS only;
#                 minimum TLS 1.2
#   G2 SQL      - Microsoft Entra-only authentication (no SQL logins), at
#                 creation and afterwards; minimum TLS 1.2
#   G3 Key Vault - RBAC (role-based access control) permission model, not
#                 the legacy access policies
#   G4 Storage  - shared-key (account key) access off: Microsoft Entra ID
#                 only (2026-10-13, in the same pull request that turned
#                 the last three accounts' keys off - their update sets
#                 the key setting to false, so it passes the rule)
#
# Added 2026-10-14 (owner's decision), locking in stage 08f. Each rule
# already passed on every resource it covers (Azure Policy results, the
# same day), and our modules set these values in the CREATE request
# (network_rules / network_acls inline), so a new account or vault is
# never refused half-built:
#   G5 Storage  - firewall default action Deny, and the trusted Azure
#                 services bypass kept (Azure Monitor's diagnostic
#                 settings and other platform services pass through it)
#   G6 Key Vault - firewall on (or public access off); soft delete on
#   G7 Log Analytics - workspaces accept Microsoft Entra ID ingestion
#                 only (no workspace keys)
#   G8 Regions  - a resource sits in its resource group's region, so the
#                 -wus / -cnc names stay true and one region's outage
#                 takes only that region's groups with it. "global"
#                 resources (action groups, alerts) are exempt by the
#                 rule itself. It also stops Azure re-creating a Network
#                 Watcher in a group from another region (how
#                 NetworkWatcher_northcentralus appeared).
# Added 2026-10-17 (owner's decision): the last two report-only checks that
# offer Deny, so every audit policy that CAN deny now does. Both passed on
# all 14 storage accounts the same day, and neither can refuse our modules'
# requests (no account sets a key expiration policy; Terraform can't create
# classic storage):
#   G9 Storage  - no expired account keys (matches only an account with a
#                 key expiration policy whose keys are past it - shared keys
#                 are off everywhere (G4), so this keeps a policy from being
#                 set while stale keys exist); no classic
#                 (Microsoft.ClassicStorage) accounts
# Added 2026-10-26 (owner's decision, stage 07-10): the one App Service
# check that offers Deny. Both review apps passed it (and the three
# checks below) the same day; the web module sets https_only in the
# CREATE request, so the cold DR app is never refused half-built:
#   G10 App Service - apps and deployment slots HTTPS only. The other
#                 hardening checks (TLS 1.2, FTP off, remote debugging
#                 off) are AuditIfNotExists only: they read the app's
#                 config/web child after the fact, so they can't refuse a
#                 request. The web module, Checkov and nightly drift
#                 detection enforce those. Exposure is never denied: the
#                 production app is public by design (ADR-0015).
#   Not made Deny: Key Vault purge protection (dev and test vaults are
#   off on purpose - every update to them would be refused) and the
#   AuditIfNotExists checks (they can't deny; Terraform plus nightly drift
#   detection enforces those).
#
# One initiative, one assignment: a single place to see and change the
# guardrails. Its "effect" parameter is Deny; in an emergency, a PR can
# set it to Audit on the assignment to lift every guardrail at once,
# reviewed and recorded like any other change. Policy is evaluated
# globally, so no region outage affects it. Free.
#
# No diagnostic settings: definitions and assignments have no log
# categories. Every denied request reaches the Activity Log (Policy
# category) and the security-denials alert.
# ---------------------------------------------------------------------

locals {
  # reference id => built-in policy definition (verified 2026-10-08).
  guardrail_policies = {
    "storage-no-public-blob-access" = { id = "4fa4b6c0-31ca-4c0d-b10d-24b96f62a751", params = {} } # Storage account public access should be disallowed
    "storage-https-only"            = { id = "404c3081-a854-4457-ae30-26a93ef643f9", params = {} } # Secure transfer to storage accounts should be enabled
    "storage-min-tls-1-2"           = { id = "fe83a0eb-a853-422d-aac2-1bffd182c5d0", params = { minimumTlsVersion = { value = "TLS1_2" } } }
    "sql-entra-only-at-creation"    = { id = "abda6d70-9778-44e7-84a8-06713e6db027", params = {} } # Azure SQL logical servers: Entra-only authentication during creation
    "sql-entra-only"                = { id = "b3a22bc9-66de-45fb-98fa-00f5df42f41a", params = {} } # Azure SQL Database should have Entra-only authentication enabled
    "sql-min-tls-1-2"               = { id = "32e6bbec-16b6-44c2-be37-c5b672d103cf", params = {} } # Azure SQL Database should be running TLS 1.2 or newer
    "keyvault-rbac-only"            = { id = "12d4fa5e-1f9f-4c21-97a9-b99b3c6611b5", params = {} } # Azure Key Vault should use RBAC permission model
    "storage-no-shared-key"         = { id = "8c6a50c6-9ffd-4ae7-986f-5fa6111f9a54", params = {} } # Storage accounts should prevent shared key access (verified 2026-10-13, version 2.1.0)

    # G5-G8 (verified 2026-10-14; built-in versions noted).
    "storage-firewall-deny"             = { id = "34c877ad-507e-4c82-993e-3452a6e0ad3c", params = {} } # Storage accounts should restrict network access (1.2.0)
    "storage-trusted-services-bypass"   = { id = "c9d007d0-c057-4772-b18c-01e546713bcd", params = {} } # Storage accounts should allow access from trusted Microsoft services (1.0.0)
    "keyvault-firewall-on"              = { id = "55615ac9-af46-4a59-874e-391cc3dfb490", params = {} } # Azure Key Vault should have firewall enabled or public network access disabled (3.3.0)
    "keyvault-soft-delete"              = { id = "1e66c121-a66a-4b1f-9b83-0fd99bf0fc2d", params = {} } # Key vaults should have soft delete enabled (3.1.0)
    "loganalytics-entra-only-ingestion" = { id = "e15effd4-2278-4c65-a0da-4d6f6d1890e2", params = {} } # Log Analytics Workspaces should block non-Azure Active Directory based ingestion (1.0.0)
    "location-matches-resource-group"   = { id = "0a914e76-4921-4c19-b460-a2d36003525a", params = {} } # Audit resource location matches resource group location (2.1.0; Deny here)

    # G9 (verified 2026-10-17; built-in versions noted).
    "storage-keys-not-expired" = { id = "044985bb-afe1-42cd-8a36-9d5d42424537", params = {} } # Storage account keys should not be expired (3.0.0)
    "storage-no-classic"       = { id = "37e0d2fe-28a5-43d6-a273-67d37d1f5606", params = {} } # Storage accounts should be migrated to new Azure Resource Manager resources (1.0.0)

    # G10 (verified 2026-10-26; built-in versions noted).
    "appservice-https-only"       = { id = "a4af4a39-4135-47fb-b175-47fbdf85311d", params = {} } # App Service apps should only be accessible over HTTPS (4.0.0)
    "appservice-slots-https-only" = { id = "ae1b9a8c-dfce-4605-bd91-69213b4a26fc", params = {} } # App Service app slots should only be accessible over HTTPS (2.0.0)
  }
}

locals {
  # Azure refuses a policy set definition description over 512 characters,
  # and only at apply: the dry run can't see it (G9's first deploy,
  # #20261017.9, failed on 516 - REG-CHANGES-PIR, PIR-2026-003). The
  # precondition below makes the plan fail instead.
  guardrails_description = "Blocks public blob access, plain HTTP, TLS below 1.2, shared-key access, expired keys, an open firewall or no trusted-services bypass on storage, and classic storage; SQL servers without Entra-only authentication or below TLS 1.2; Key Vaults without the RBAC permission model, a firewall or soft delete; Log Analytics workspaces accepting key-based ingestion; App Service apps and slots without HTTPS only; resources outside their resource group's region. Terraform: shared/subscription/guardrails.tf."
}

resource "azurerm_policy_set_definition" "guardrails" {
  name         = "psd-iaclab-deny-guardrails"
  policy_type  = "Custom"
  display_name = "iaclab: deny guardrails (storage, SQL, Key Vault, Log Analytics, App Service, regions)"
  description  = local.guardrails_description
  metadata     = jsonencode({ category = "Guardrails" })

  parameters = jsonencode({
    effect = {
      type          = "String"
      defaultValue  = "Deny"
      allowedValues = ["Deny", "Audit", "Disabled"]
      metadata      = { displayName = "Effect", description = "Deny blocks; Audit only reports (emergency use, by PR)." }
    }
  })

  dynamic "policy_definition_reference" {
    for_each = local.guardrail_policies
    content {
      reference_id         = policy_definition_reference.key
      policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/${policy_definition_reference.value.id}"
      parameter_values     = jsonencode(merge({ effect = { value = "[parameters('effect')]" } }, policy_definition_reference.value.params))
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.guardrails_description) <= 512
      error_message = "The guardrails description is over Azure's 512-character limit for a policy set definition: shorten local.guardrails_description."
    }
  }
}

resource "azurerm_subscription_policy_assignment" "guardrails" {
  name                 = "pa-iaclab-deny-guardrails"
  subscription_id      = data.azurerm_subscription.current.id
  policy_definition_id = azurerm_policy_set_definition.guardrails.id
  display_name         = "Deny: iaclab guardrails (storage, SQL, Key Vault, Log Analytics, App Service, regions)"
  description          = "Blocks insecure storage, SQL, Key Vault, Log Analytics and App Service settings and out-of-region resources (G1-G10). Owner's decisions 2026-10-08, 2026-10-14, 2026-10-17 and 2026-10-26. To lift in an emergency, set effect = Audit here by PR."
  enforce              = true

  parameters = jsonencode({ effect = { value = "Deny" } })

  non_compliance_message {
    content = "Blocked by iaclab deny guardrails: storage needs public blob access off, HTTPS only, TLS 1.2, shared keys off, no expired keys, firewall default Deny and the trusted-services bypass, and no classic accounts; SQL needs Entra-only authentication and TLS 1.2; Key Vault needs the RBAC permission model, a firewall and soft delete; Log Analytics needs Entra-only ingestion; App Service apps and slots need HTTPS only; every resource must be in its resource group's region. Fix the setting in Terraform."
  }
}
