# ---------------------------------------------------------------------
# Data classification (roadmap C4; POL-DATA; owner's decisions 2026-10-08):
# every taggable resource carries data_classification = restricted,
# confidential, internal or public. This custom policy AUDITS it - like the
# ten compliance initiatives, it never denies or modifies anything (a
# "modify" effect would change resources behind Terraform's back, which
# the nightly drift run would then report). Its results appear in
# GEN-POLICY with the other pa-iaclab-audit-* assignments.
#
# Mode "Indexed": only resource types that support tags are evaluated, so
# diagnostic settings, role assignments and other untaggable types are
# never flagged. Resource groups aren't evaluated in this mode either;
# Terraform tags them anyway. Azure-managed resources Terraform doesn't own
# (e.g. traffic analytics' NWTA data collection rules) will show as
# non-compliant - expected, and visible in GEN-POLICY.
#
# No diagnostic settings: policy definitions and assignments have no log
# categories; their changes and decisions reach the Activity Log.
# ---------------------------------------------------------------------

locals {
  data_classes = ["restricted", "confidential", "internal", "public"]
}

resource "azurerm_policy_definition" "data_classification" {
  name         = "pd-iaclab-audit-data-classification"
  policy_type  = "Custom"
  mode         = "Indexed"
  display_name = "iaclab: audit resources without a valid data_classification tag"
  description  = "Audits any taggable resource whose data_classification tag is missing or not one of: ${join(", ", local.data_classes)} (POL-DATA). Managed by Terraform (terraform/shared/subscription/data-classification.tf)."
  metadata     = jsonencode({ category = "Tags" })

  policy_rule = jsonencode({
    if = {
      anyOf = [
        { field = "tags['data_classification']", exists = "false" },
        { field = "tags['data_classification']", notIn = local.data_classes },
      ]
    }
    then = { effect = "audit" }
  })
}

resource "azurerm_subscription_policy_assignment" "data_classification" {
  name                 = "pa-iaclab-audit-data-classification"
  subscription_id      = data.azurerm_subscription.current.id
  policy_definition_id = azurerm_policy_definition.data_classification.id
  display_name         = "Audit only: data_classification tag (iaclab)"
  description          = "Report-only: lists resources without a valid data_classification tag (POL-DATA). Never denies or changes anything."

  non_compliance_message {
    content = "Tag this resource data_classification = restricted, confidential, internal or public (POL-DATA), in Terraform."
  }
}
