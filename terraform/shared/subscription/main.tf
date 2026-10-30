# Subscription-wide settings that belong to no region: the cost budget,
# the subscription Activity Log's diagnostic setting, and alerting
# (alerts.tf). One of four
# "shared" roots - see terraform/shared/README.md. Reads no regional
# resource, so no single region's outage blocks it.
# Changed only through pull requests.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    # Only for the security-changes alert (alerts.tf): one activity-log
    # alert with a list of operations, which azurerm can't express.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}

# No credentials block: uses whatever `az` is signed in as (you, locally,
# or the pipeline agent, which is signed in as you).
provider "azurerm" {
  features {}
}

# Same sign-in as azurerm.
provider "azapi" {}

data "azurerm_subscription" "current" {}

# Where the Activity Log goes: the platform workspace, managed in
# terraform/shared/wus. A plain ID string (not a data source), so this
# root never reads West US to plan.
locals {
  platform_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus"

  # The West US write-once archive (terraform/modules/archive, managed in
  # shared/wus). The Activity Log has no region, so any archive will do.
  archive_wus_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-archive-wus/providers/Microsoft.Storage/storageAccounts/stiaclabarchivewus"
}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-log-to-log-iaclab-platform-wus"
  target_resource_id         = data.azurerm_subscription.current.id
  log_analytics_workspace_id = local.platform_workspace_id

  # Second copy, write-once for 365 days (GAP-AU-IMMUTABLE; owner
  # 2026-10-16). The canary for every other setting: the archives allow
  # no shared keys, and whether Azure Monitor writes to such an account
  # isn't documented - this proves it before the rest follow. Exporting
  # the Activity Log is free. (The name predates the second destination;
  # renaming would replace the setting.)
  storage_account_id = local.archive_wus_id

  enabled_log { category = "Administrative" } # create/update/delete of resources, role assignments
  enabled_log { category = "Security" }       # Microsoft Defender for Cloud alerts
  enabled_log { category = "Policy" }         # Azure Policy decisions - e.g. the allowed-regions policy denying something
  enabled_log { category = "ServiceHealth" }  # Azure incidents affecting this subscription
  enabled_log { category = "Alert" }          # Azure Monitor alerts firing
}

# Who wrote or deleted Terraform state. Reads are left out - the
# pipeline reads state constantly, which would be noise.

# ---------------------------------------------------------------------
# Cost guard: budgets for the whole subscription, with email alerts as
# ACTUAL spend (not forecast) passes each threshold (see below).
# A budget only alerts - it never stops or deletes anything. Azure
# checks spend about once a day, so an alert can lag the spend by up to
# a day or so. Emails come from azure-noreply@microsoft.com.
#
# The recipient address is kept out of the repo: it's the secret
# variable OWNER_ALERT_EMAILS in the Azure DevOps variable group
# vg-iaclab-contacts, passed in as TF_VAR_owner_alert_emails (see
# docs/01-cicd-setup.md and this folder's README).
#
# No diagnostic setting: budgets don't offer any. Budget changes are in
# the subscription Activity Log (platform workspace).
# ---------------------------------------------------------------------

variable "owner_alert_emails" {
  description = "Who gets every alert email: budget, security changes, log alerts and Defender for Cloud. From the secret OWNER_ALERT_EMAILS in the Azure DevOps variable group vg-iaclab-contacts (never in the repo): one or more addresses separated by commas, e.g. you@example.com or a@x.com, b@y.com."
  # A plain string, not list(string): Terraform reads a string variable's
  # environment value literally, so the Library holds plain text and no
  # Terraform syntax (a list variable's value must be HCL, and a bare
  # address fails to parse - PR #80's first dry run). The old list form
  # ["a@x.com"] is still accepted: brackets and quotes are ignored.
  type = string
  # Kept out of plan output and the pipeline logs: the pipeline secret
  # masks only its exact value, not an address inside it - PR #70's first
  # dry run printed the address before this was set.
  sensitive = true

  validation {
    condition = length([for e in split(",", replace(var.owner_alert_emails, "/[\\[\\]\"]/", "")) : trimspace(e) if trimspace(e) != ""]) > 0 && alltrue([
      for e in split(",", replace(var.owner_alert_emails, "/[\\[\\]\"]/", "")) : can(regex("^[^@\\s]+@[^@\\s]+\\.[A-Za-z]{2,}$", trimspace(e))) if trimspace(e) != ""
    ])
    error_message = "OWNER_ALERT_EMAILS (variable group vg-iaclab-contacts) must be one or more email addresses separated by commas, e.g. you@example.com."
  }
}

locals {
  # The addresses as a list, for the action group, budget and security
  # contact (still sensitive, since it comes from a sensitive variable).
  owner_alert_emails = [for e in split(",", replace(var.owner_alert_emails, "/[\\[\\]\"]/", "")) : trimspace(e) if trimspace(e) != ""]
}

variable "security_contact_phone" {
  description = "Phone number Microsoft's security team calls about a confirmed compromise (Defender for Cloud security contact). From the secret SECURITY_CONTACT_PHONE in the variable group vg-iaclab-contacts (never in the repo)."
  type        = string
  sensitive   = true

  validation {
    # International (E.164) format: + then up to 15 digits, e.g. +14235550100.
    condition     = can(regex("^\\+[1-9][0-9]{6,14}$", var.security_contact_phone))
    error_message = "SECURITY_CONTACT_PHONE must be in international format: + then country code and number, digits only (e.g. +14235550100)."
  }
}

# Two budgets (wind-down W-1, ADR-0016; owner 2026-10-29). The
# subscription is Azure for Students: ONE $100 credit for its 12 months,
# not $100 a month (the earlier framing, corrected here). The credit
# budget watches the whole credit; the monthly one is the run-rate
# tripwire, so a regression shows within a month, not when the credit is
# gone. Budgets are free.
locals {
  budget_alert_thresholds        = [50, 80, 90]     # percent of the monthly amount
  credit_budget_alert_thresholds = [70, 80, 90, 95] # percent of the credit
}

resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "budget-iaclab-monthly"
  subscription_id = data.azurerm_subscription.current.id
  amount          = 5 # USD per calendar month: the wind-down's target is about $1
  time_grain      = "Monthly"

  time_period {
    start_date = "2026-09-01T00:00:00Z" # budgets must start on the 1st of a month; no end date = runs on
  }

  dynamic "notification" {
    for_each = local.budget_alert_thresholds

    content {
      enabled        = true
      threshold      = notification.value
      threshold_type = "Actual"
      operator       = "GreaterThanOrEqualTo"
      contact_emails = local.owner_alert_emails
    }
  }

  # Azure fills in an end date 10 years out when none is given; without
  # this, every plan would show it as a change.
  lifecycle {
    ignore_changes = [time_period[0].end_date]
  }
}

resource "azurerm_consumption_budget_subscription" "credit" {
  name            = "budget-iaclab-subscription"
  subscription_id = data.azurerm_subscription.current.id
  amount          = 100 # USD: the whole Azure for Students credit (usage began 2026-09-25)
  time_grain      = "Annually"

  time_period {
    start_date = "2026-09-01T00:00:00Z" # the 1st of the month the credit began
  }

  dynamic "notification" {
    for_each = local.credit_budget_alert_thresholds

    content {
      enabled        = true
      threshold      = notification.value
      threshold_type = "Actual"
      operator       = "GreaterThanOrEqualTo"
      contact_emails = local.owner_alert_emails
    }
  }

  lifecycle {
    ignore_changes = [time_period[0].end_date]
  }
}

# Moved here from the state root (2026-09-27): adopted as-is.
import {
  to = azurerm_monitor_diagnostic_setting.activity_log
  id = "/subscriptions/00000000-0000-0000-0000-000000000000|activity-log-to-log-iaclab-platform-wus"
}

import {
  to = azurerm_consumption_budget_subscription.monthly
  id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Consumption/budgets/budget-iaclab-monthly"
}

# ---------------------------------------------------------------------
# Compliance measurement (phase C2, approved 2026-09-28): Microsoft's
# built-in regulatory-compliance initiatives, assigned to the whole
# subscription in REPORT-ONLY mode (enforce = false, i.e. enforcement
# mode DoNotEnforce). They evaluate every resource and report compliant
# / non-compliant per framework control; they never deny, deploy or
# modify anything. Evaluation is free for Azure resources.
#
# Three initiatives (NIST SP 800-53, PCI DSS, HITRUST/HIPAA) contain a
# few deploy/modify policies, so Azure requires those assignments to
# have a managed identity. It gets NO role assignments: with enforcement
# off and no permissions, it can't change anything even if a
# remediation were started. Its location is metadata only - policy
# evaluation is global, so no region outage affects it.
#
# No diagnostic settings: assignments have no log categories. Policy
# decisions reach the platform workspace through the Activity Log's
# "Policy" category (above). See compliance/README.md.
# ---------------------------------------------------------------------
locals {
  audit_initiatives = {
    "cis-azure-2-0-0" = { display = "CIS Microsoft Azure Foundations Benchmark v2.0.0", id = "06f19060-9e68-4070-92ca-f15cc126059e", identity = false }
    "nist-csf-2-0"    = { display = "NIST CSF v2.0", id = "184a0e05-7b06-4a68-bbbe-13b8353bc613", identity = false }
    "iso27001-2022"   = { display = "ISO/IEC 27001:2022", id = "5e4ff661-23bf-42fa-8e3a-309a55091cc7", identity = false }
    "iso27002-2022"   = { display = "ISO/IEC 27002:2022", id = "e3030e83-88d5-4f23-8734-6577a2c97a32", identity = false }
    "iso27017-2015"   = { display = "ISO/IEC 27017:2015", id = "f48ecfa6-581c-43f9-8141-cd4adc72cf26", identity = false }
    "nist-800-53-r5"  = { display = "NIST SP 800-53 Rev. 5", id = "179d1daa-458f-4e47-8086-2a68d0d6c38f", identity = true }
    "nist-800-171-r3" = { display = "NIST SP 800-171 Rev. 3", id = "38916c43-6876-4971-a4b1-806aa7e55ccc", identity = false }
    "soc2-type2"      = { display = "SOC 2 Type 2", id = "4054785f-702b-4a98-9215-009cbd58b141", identity = false }
    "pci-dss-4-0-1"   = { display = "PCI DSS v4.0.1", id = "a06d5deb-24aa-4991-9d58-fa7563154e31", identity = true }
    "hipaa-hitrust"   = { display = "HITRUST/HIPAA", id = "a169a624-5599-4385-a696-c8d643089fab", identity = true }
  }

  # SOC 2 Type 2 has three required parameters, all for Kubernetes
  # containers. No Kubernetes exists here, so they never evaluate
  # anything; the values are Microsoft's own examples.
  audit_initiative_parameters = {
    "soc2-type2" = {
      "allowedContainerImagesRegex-febd0533-8e55-448f-b837-bd0e06f16469" = { value = "^.+azurecr.io/.+$" }
      "cpuLimit-e345eecc-fa47-480f-9e88-67dcc122b164"                    = { value = "200m" }
      "memoryLimit-e345eecc-fa47-480f-9e88-67dcc122b164"                 = { value = "1Gi" }
    }

    # HITRUST/HIPAA's "Audit diagnostic setting for selected resource types"
    # (7f89b1eb) by default requires every diagnostic setting to ship
    # METRICS to the workspace as well as logs. Our standard (STD-LOGGING,
    # owner's decision 2026-10-08, option A) is logs only: platform metrics
    # are kept free for 93 days by Azure Monitor itself, and the audit
    # evidence HITRUST 09.aa asks for is in the 365-day logs. Exporting
    # metrics would add ~1.5-2 GB/month of ingestion for no audit value.
    # Setting the parameter to false makes the check match what we deploy
    # (AllMetrics enabled = false) instead of exempting it.
    "hipaa-hitrust" = {
      "metricsEnabled-7f89b1eb-583c-429a-8828-af049802c1d9" = { value = false }
    }

    # "Keys should have a rotation policy ensuring that their rotation is
    # scheduled within the specified number of days after creation"
    # (d8cf8476): these four initiatives default to 30 days. Our
    # cryptoperiod (STD-CRYPTO, owner's decision 2026-10-18) is ONE YEAR
    # for the matter keys - key-wrapping keys, within NIST SP 800-57 Part 1's
    # "up to 2 years" - with automatic rotation; PCI DSS 3.6.1.4 asks for a
    # defined cryptoperiod, not 30 days. As for HITRUST's metrics above,
    # the parameter makes the check measure our standard instead of an
    # exemption hiding it. CIS also has the parameter but not the policy.
    "iso27002-2022"   = local.key_rotation_parameter
    "iso27017-2015"   = local.key_rotation_parameter
    "nist-800-171-r3" = local.key_rotation_parameter
    "pci-dss-4-0-1"   = local.key_rotation_parameter
  }

  key_rotation_parameter = {
    "maximumDaysToRotate-d8cf8476-a2ec-4916-896e-992351803c44" = { value = 365 }
  }
}

resource "azurerm_subscription_policy_assignment" "audit" {
  for_each = local.audit_initiatives

  name                 = "pa-iaclab-audit-${each.key}"
  display_name         = "Audit only: ${each.value.display}"
  description          = "Report-only measurement of ${each.value.display} (compliance phase C2). Enforcement is off: nothing is denied, deployed or modified. Managed by Terraform (terraform/shared/subscription)."
  subscription_id      = data.azurerm_subscription.current.id
  policy_definition_id = "/providers/Microsoft.Authorization/policySetDefinitions/${each.value.id}"
  enforce              = false

  location = each.value.identity ? "westus" : null
  dynamic "identity" {
    for_each = each.value.identity ? [1] : []
    content {
      type = "SystemAssigned"
    }
  }

  parameters = contains(keys(local.audit_initiative_parameters), each.key) ? jsonencode(local.audit_initiative_parameters[each.key]) : null
}

output "audit_policy_assignment_ids" {
  description = "The report-only compliance initiative assignments (compliance evidence)."
  value       = { for k, a in azurerm_subscription_policy_assignment.audit : k => a.id }
}
