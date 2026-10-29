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

# A daily cap reached in ANY of the five workspaces: one rule, one query
# across all of them (tested 2026-10-07). Workspace IDs are plain strings,
# so this root still plans with no region reachable.
locals {
  capped_workspaces = {
    platform = local.platform_workspace_id
    dev      = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-dev-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-dev-wus"
    test     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-test-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-test-wus"
    prod     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-prod-wus"
    prod_dr  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-prod-cnc/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-prod-cnc"
  }
}

# The public showcase's request spike (showcase S-5, design section 7;
# name approved 2026-10-25, threshold by the owner 2026-10-29): more than
# 1,000 requests to prod's review app in 15 minutes. The busiest real
# 15 minutes in the 14 days before was 84 (the pipeline's smoke test); one
# address alone is held to 1,800 by the app's rate limit, so this catches a
# crawler or a distributed burst early. Rows include throttled (429)
# answers - those are the abuse. Muted for an hour once fired. About
# $0.50/month; an alert rule has no diagnostic settings. The DR app has
# none: it exists only in a drill or a failover.
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "review_requests" {
  name                = "alert-iaclab-review-requests-prod-wus"
  resource_group_name = azurerm_resource_group.alerts.name
  location            = azurerm_resource_group.alerts.location
  description         = "Over 1,000 requests to the public review app (app-iaclab-review-prod-wus) in 15 minutes: a crawler, a burst or an attack. See AppServiceHTTPLogs for the addresses and the 429s; to close the door, docs/operations.md. Managed by Terraform (terraform/shared/subscription/alerts.tf)."
  severity            = 2
  enabled             = true
  tags                = azurerm_resource_group.alerts.tags

  scopes                            = [local.capped_workspaces.prod]
  evaluation_frequency              = "PT15M"
  window_duration                   = "PT15M"
  mute_actions_after_alert_duration = "PT1H"

  criteria {
    # LF only, as for the rules below (PR 92).
    query = replace(<<-KQL
      AppServiceHTTPLogs
      | where _ResourceId endswith "/providers/microsoft.web/sites/app-iaclab-review-prod-wus"
    KQL
    , "\r", "")
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 1000
  }

  action {
    action_groups = [azurerm_monitor_action_group.owner.id]
  }
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "log_daily_cap" {
  name                = "alert-iaclab-log-daily-cap"
  resource_group_name = azurerm_resource_group.alerts.name
  location            = azurerm_resource_group.alerts.location
  description         = "A Log Analytics workspace reached its daily ingestion cap: logs are being dropped until the daily reset. Managed by Terraform (terraform/shared/subscription/alerts.tf)."
  severity            = 1
  enabled             = true
  tags                = azurerm_resource_group.alerts.tags

  # Runs in the platform workspace and reads the other four with workspace().
  scopes               = [local.capped_workspaces.platform]
  evaluation_frequency = "PT15M"
  window_duration      = "PT15M"

  criteria {
    # replace(..., "\r", ""): the query is stored in Azure as written, and a
    # Windows checkout (the owner's PC) has CR+LF line endings where a Linux
    # one (the pipeline pools) has LF - the same query would look changed on
    # every switch between them (PR 92's dry run). Normalized to LF.
    query = replace(<<-KQL
      union isfuzzy=true _LogOperation, ${join(", ", [for k, id in local.capped_workspaces : "workspace('${id}')._LogOperation" if k != "platform"])}
      | where Category =~ "Ingestion"
      | where Detail contains "OverQuota"
    KQL
    , "\r", "")
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.owner.id]
  }
}

# Log CONTENT that means someone was refused (owner's design, 2026-10-08;
# GAP-AU-REVIEW): one rule, four signals, each row labelled with which one
# fired. Tested on 14 days of real logs: quiet - its only match was a
# deliberate write attempt with a read-only auditor link (2026-10-06).
# Deliberately NOT alerted (noise, measured): Key Vault "Authentication /
# Unauthorized" (every client's sign-in handshake) and
# "CertificateContactsGet / Forbidden" (Terraform's own refresh).
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "security_denials" {
  name                = "alert-iaclab-security-denials"
  resource_group_name = azurerm_resource_group.alerts.name
  location            = azurerm_resource_group.alerts.location
  description         = "Access was refused: a SQL login failed, a Key Vault secret operation was denied, Azure Policy denied a change, or state/evidence storage refused a request. The Signal column says which. Managed by Terraform (terraform/shared/subscription/alerts.tf)."
  severity            = 2
  enabled             = true
  tags                = azurerm_resource_group.alerts.tags

  # Runs in the platform workspace (Activity Log, storage logs) and reads
  # the four environment workspaces (SQL and Key Vault audit) with workspace().
  scopes               = [local.capped_workspaces.platform]
  evaluation_frequency = "PT15M"
  window_duration      = "PT15M"

  criteria {
    # replace(..., "\r", ""): the query is stored in Azure as written, and a
    # Windows checkout (the owner's PC) has CR+LF line endings where a Linux
    # one (the pipeline pools) has LF - the same query would look changed on
    # every switch between them (PR 92's dry run). Normalized to LF.
    query = replace(<<-KQL
      let diag = union isfuzzy=true AzureDiagnostics, ${join(", ", [for k, id in local.capped_workspaces : "workspace('${id}').AzureDiagnostics" if k != "platform"])};
      let sqlFailed = diag
          | where Category == "SQLSecurityAuditEvents" and column_ifexists("action_name_s", "") == "DATABASE AUTHENTICATION FAILED"
          | project TimeGenerated, Signal = "SQL failed login", Target = Resource, Detail = strcat(column_ifexists("server_principal_name_s", ""), " from ", column_ifexists("client_ip_s", ""));
      let kvDenied = diag
          | where ResourceProvider == "MICROSOFT.KEYVAULT" and Category == "AuditEvent" and OperationName startswith "Secret" and ResultSignature == "Forbidden"
          | project TimeGenerated, Signal = "Key Vault secret access denied", Target = Resource, Detail = strcat(OperationName, " by ", column_ifexists("identity_claim_upn_s", ""), column_ifexists("identity_claim_oid_g", ""), " from ", CallerIPAddress);
      let policyDenied = AzureActivity
          | where CategoryValue == "Policy" and OperationNameValue =~ "Microsoft.Authorization/policies/deny/action"
          | project TimeGenerated, Signal = "Azure Policy denied a change", Target = _ResourceId, Detail = Caller;
      let storageDenied = StorageBlobLogs
          | where StatusCode in (401, 403) and (AccountName startswith "stiaclabtfstate" or AccountName startswith "stiaclabevidence")
          | project TimeGenerated, Signal = "State/evidence storage access denied", Target = AccountName, Detail = strcat(OperationName, " ", StatusText, " via ", AuthenticationType, " from ", CallerIpAddress);
      union sqlFailed, kvDenied, policyDenied, storageDenied
    KQL
    , "\r", "")
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.owner.id]
  }
}

# Azure Policy got worse (GAP-CA-NOTIFY, the remaining half; owner,
# 2026-10-14): any resource NON-COMPLIANT - and not exempt - with one of
# our assignments (the pa-iaclab-* report-only and deny assignments) or
# Defender for Cloud's ASC Default. Since 2026-10-14 every one of them is
# at 100%, so any row is a regression: a new resource built wrong, a
# setting changed, or a check Microsoft added. Exempt findings never show
# (they are "Exempt", not "NonCompliant").
#
# Why Azure Resource Graph (arg("")) and not the Activity Log: Policy
# events in the Activity Log come only from writes (not the daily scan),
# AuditIfNotExists events don't say which assignment raised them, and
# Microsoft's own mandatory-MFA audits (sys.mfa-*) would drown it (616 in
# 30 days). Resource Graph holds the current state of every evaluation,
# exemptions applied. Query tested 2026-10-14 from the platform workspace.
#
# Hourly; once fired it stays quiet for a day (mute_actions), so a finding
# being fixed doesn't email every hour. About $0.50/month.
#
# Its own (system-assigned) identity runs the query - Resource Graph
# answers only what that identity may read. Its Reader role on the
# subscription is tier 0 (terraform/shared/identity, 2026-10-15). Not a
# user-assigned identity: the pipeline's deployer role may not create
# managed identities (stage 08d). Created switched off (2026-10-14) and
# switched on with its Reader role, once the query returned no rows.
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "policy_noncompliant" {
  name                = "alert-iaclab-policy-noncompliant"
  resource_group_name = azurerm_resource_group.alerts.name
  location            = azurerm_resource_group.alerts.location
  description         = "A resource is non-compliant (and not exempt) with an iaclab Azure Policy assignment or Defender for Cloud's ASC Default: something got worse. Each row names the resource, assignment and policy. Managed by Terraform (terraform/shared/subscription/alerts.tf)."
  severity            = 3
  enabled             = true
  tags                = azurerm_resource_group.alerts.tags

  # A log search alert needs a workspace scope; arg("") reads Resource Graph.
  scopes                            = [local.capped_workspaces.platform]
  evaluation_frequency              = "PT1H"
  window_duration                   = "PT1H"
  mute_actions_after_alert_duration = "P1D"
  skip_query_validation             = true # tier 0 (its Reader role) applies after this root in every run

  identity {
    type = "SystemAssigned"
  }

  criteria {
    # LF-normalized, like the rules above.
    query = replace(<<-KQL
      arg("").policyresources
      | where type =~ "microsoft.policyinsights/policystates"
      | where tostring(properties.complianceState) =~ "NonCompliant"
      | extend Assignment = tostring(properties.policyAssignmentName)
      | where Assignment startswith "pa-iaclab-" or Assignment =~ "SecurityCenterBuiltIn"
      | project Resource = tostring(properties.resourceId), Assignment, Policy = tostring(properties.policyDefinitionName), Reference = tostring(properties.policyDefinitionReferenceId)
    KQL
    , "\r", "")
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.owner.id]
  }
}

output "policy_alert_principal_id" {
  description = "Object (principal) ID of alert-iaclab-policy-noncompliant's own identity, for its Reader role in terraform/shared/identity (tier 0)."
  value       = azurerm_monitor_scheduled_query_rules_alert_v2.policy_noncompliant.identity[0].principal_id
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
