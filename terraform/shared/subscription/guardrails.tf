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
  }
}

resource "azurerm_policy_set_definition" "guardrails" {
  name         = "psd-iaclab-deny-guardrails"
  policy_type  = "Custom"
  display_name = "iaclab: deny guardrails (storage, SQL, Key Vault)"
  description  = "Preventive controls: blocks public blob access, plain HTTP, TLS below 1.2 and shared-key access on storage; SQL servers without Entra-only authentication or below TLS 1.2; Key Vaults without the RBAC permission model. Managed by Terraform (terraform/shared/subscription/guardrails.tf)."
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
}

resource "azurerm_subscription_policy_assignment" "guardrails" {
  name                 = "pa-iaclab-deny-guardrails"
  subscription_id      = data.azurerm_subscription.current.id
  policy_definition_id = azurerm_policy_set_definition.guardrails.id
  display_name         = "Deny: iaclab guardrails (storage, SQL, Key Vault)"
  description          = "Blocks insecure storage, SQL and Key Vault settings (G1-G4). Owner's decision 2026-10-08. To lift in an emergency, set effect = Audit here by PR."
  enforce              = true

  parameters = jsonencode({ effect = { value = "Deny" } })

  non_compliance_message {
    content = "Blocked by iaclab deny guardrails: storage needs public blob access off, HTTPS only, TLS 1.2 and shared keys off; SQL needs Entra-only authentication and TLS 1.2; Key Vault needs the RBAC permission model. Fix the setting in Terraform."
  }
}
