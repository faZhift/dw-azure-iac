# ---------------------------------------------------------------------
# Alerting (roadmap C4, owner's decisions 2026-10-07): email the owner -
# the same address as the budget alerts (local.owner_alert_emails, kept
# out of the repo) - when something security-relevant changes, and when
# a Log Analytics workspace hits its daily cap (logs would be dropped for
# the rest of the day). Closes GAP-AU-CAP-ALERT and the free part of
# GAP-AU-REVIEW.
#
# Costs: activity-log alerts and the first 1,000 emails a month are free;
# each log search alert is about $0.50/month (security-denials every 15
# minutes, policy-noncompliant hourly).
#
# No diagnostic settings: action groups and alert rules have no log
# categories. Creating, changing or firing them is in the subscription
# Activity Log (categories Administrative and Alert, platform workspace).
#
# The resource group lives in West US, like the platform workspace. The
# alerts themselves are global: they keep firing during a West US outage;
# only changing them waits for West US to come back.
# ---------------------------------------------------------------------

resource "azurerm_resource_group" "alerts" {
  name     = "rg-iaclab-alerts-wus"
  location = "westus"

  tags = {
    workload            = "iaclab"
    purpose             = "alerting"
    managedBy           = "terraform"
    data_classification = "internal" # POL-DATA class (owner, 2026-10-08)
  }
}

resource "azurerm_monitor_action_group" "owner" {
  name                = "ag-iaclab-owner"
  resource_group_name = azurerm_resource_group.alerts.name
  short_name          = "iaclabowner" # shown as the sender of SMS/push; 12 characters at most
  tags                = azurerm_resource_group.alerts.tags

  # A sensitive list (the variable is marked sensitive): every receiver
  # shows as "(sensitive value)" in plans - tested 2026-10-07.
  dynamic "email_receiver" {
    for_each = local.owner_alert_emails

    content {
      name                    = "owner-${email_receiver.key + 1}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

# Security-relevant changes, from the subscription Activity Log: one rule,
# any of these operations, only once they succeeded (each operation also
# logs a "Started" event - alerting on both would double every email).
# Expected changes made by the pipeline email too: that is the point - the
# owner sees every change to who-can-do-what, policy, locks, firewalls and
# logging, including their own.
locals {
  security_operations = {
    "Microsoft.Authorization/roleAssignments/write"                = "a role assignment created or changed"
    "Microsoft.Authorization/roleAssignments/delete"               = "a role assignment removed"
    "Microsoft.Authorization/policyAssignments/write"              = "a policy assignment created or changed"
    "Microsoft.Authorization/policyAssignments/delete"             = "a policy assignment removed"
    "Microsoft.Authorization/locks/delete"                         = "a resource lock removed"
    "Microsoft.KeyVault/vaults/delete"                             = "a Key Vault deleted"
    "Microsoft.Network/networkSecurityGroups/securityRules/write"  = "a network security rule created or changed"
    "Microsoft.Network/networkSecurityGroups/securityRules/delete" = "a network security rule removed"
    "Microsoft.Insights/diagnosticSettings/delete"                 = "a diagnostic setting (log export) removed"
    # IR-2026-001 (2026-10-21): an ETSU tenant administrator granted itself
    # PIM eligibility, activated Owner and changed a SQL server's Entra
    # admin and firewall, and only the activation's role assignment
    # alerted. These four make each of those steps alert on its own.
    "Microsoft.Authorization/roleEligibilityScheduleRequests/write" = "a PIM eligibility granted or changed"
    "Microsoft.Authorization/roleAssignmentScheduleRequests/write"  = "a PIM role activated or assigned"
    "Microsoft.Sql/servers/administrators/write"                    = "a SQL server's Entra admin changed"
    "Microsoft.Sql/servers/firewallRules/write"                     = "a SQL server firewall rule created or changed"
  }
}

# azapi, not azurerm: azurerm's activity-log alert takes ONE operation
# per rule; Azure's own format (anyOf) takes a list, so one rule covers
# them all under the owner-approved name.
resource "azapi_resource" "security_changes" {
  type      = "Microsoft.Insights/activityLogAlerts@2020-10-01"
  name      = "alert-iaclab-security-changes"
  parent_id = azurerm_resource_group.alerts.id
  location  = "global"
  tags      = azurerm_resource_group.alerts.tags

  body = {
    properties = {
      enabled     = true
      description = "Security-relevant change in subscription iaclab: ${join("; ", values(local.security_operations))}. Managed by Terraform (terraform/shared/subscription/alerts.tf)."
      scopes      = [data.azurerm_subscription.current.id]
      condition = {
        allOf = [
          { field = "category", equals = "Administrative" },
          { field = "status", equals = "Succeeded" },
          { anyOf = [for op in keys(local.security_operations) : { field = "operationName", equals = op }] },
        ]
      }
      actions = {
        actionGroups = [{ actionGroupId = azurerm_monitor_action_group.owner.id }]
      }
    }
  }
}

# The burn-down (BD-A, owner 2026-10-31; ADR-0016): the four log-search
# alerts (daily cap, security denials, policy non-compliance, the request
# spike) are gone - about $0.50 a month each, and the workspaces they read
# are destroyed. The request spike is now a metric alert (owner, wind-down
# decision W3): same name, the app's own Requests metric, no workspace.
resource "azurerm_monitor_metric_alert" "review_requests" {
  name                = "alert-iaclab-review-requests-prod-wus"
  resource_group_name = azurerm_resource_group.alerts.name
  scopes              = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.Web/sites/app-iaclab-review-prod-wus"]
  description         = "Over 1,000 requests to the public site (app-iaclab-review-prod-wus) in 15 minutes: a crawler, a burst or an attack. To close the door, docs/operations.md. Managed by Terraform (terraform/shared/subscription/alerts.tf)."
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = azurerm_resource_group.alerts.tags

  criteria {
    metric_namespace = "Microsoft.Web/sites"
    metric_name      = "Requests"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = 1000
  }

  action {
    action_group_id = azurerm_monitor_action_group.owner.id
  }
}

# Microsoft Defender for Cloud's security contact (free; Azure Policy
# "Subscriptions should have a contact email address for security issues"
# and the two "email notification for high severity alerts" checks,
# 2026-10-08): Defender emails the owner - the same address as every other
# alert, kept out of the repo - about high-severity security alerts, and
# also notifies the subscription's owners. Azure requires the name
# "default" (one contact per subscription). The phone number is for
# Microsoft's security team to call about a confirmed compromise (alerts
# themselves are email). Both values are secrets in the Azure DevOps
# variable group vg-iaclab-contacts - never in the repo or the plans.
resource "azurerm_security_center_contact" "owner" {
  name                = "default"
  email               = join(";", local.owner_alert_emails)
  phone               = var.security_contact_phone
  alert_notifications = true
  alerts_to_admins    = true
}
