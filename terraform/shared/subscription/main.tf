# Subscription-wide settings that belong to no region: the cost budget
# and the subscription Activity Log's diagnostic setting. One of four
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
  }
}

# No credentials block: uses whatever `az` is signed in as (you, locally,
# or the pipeline agent, which is signed in as you).
provider "azurerm" {
  features {}
}

data "azurerm_subscription" "current" {}

# Where the Activity Log goes: the platform workspace, managed in
# terraform/shared/wus. A plain ID string (not a data source), so this
# root never reads West US to plan.
locals {
  platform_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-iaclab-platform-wus/providers/Microsoft.OperationalInsights/workspaces/log-iaclab-platform-wus"
}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-log-to-log-iaclab-platform-wus"
  target_resource_id         = data.azurerm_subscription.current.id
  log_analytics_workspace_id = local.platform_workspace_id

  enabled_log { category = "Administrative" } # create/update/delete of resources, role assignments
  enabled_log { category = "Security" }       # Microsoft Defender for Cloud alerts
  enabled_log { category = "Policy" }         # Azure Policy decisions - e.g. the allowed-regions policy denying something
  enabled_log { category = "ServiceHealth" }  # Azure incidents affecting this subscription
  enabled_log { category = "Alert" }          # Azure Monitor alerts firing
}

# Who wrote or deleted Terraform state. Reads are left out - the
# pipeline reads state constantly, which would be noise.

# ---------------------------------------------------------------------
# Cost guard: a monthly budget for the whole subscription, with email
# alerts as ACTUAL spend (not forecast) passes 50%, 80% and 90% of it.
# A budget only alerts - it never stops or deletes anything. Azure
# checks spend about once a day, so an alert can lag the spend by up to
# a day or so. Emails come from azure-noreply@microsoft.com.
#
# The recipient address is kept out of the repo: it comes from
# budget.auto.tfvars in this folder, which git ignores (*.tfvars) and
# Terraform loads automatically. See example.tfvars for the format.
#
# No diagnostic setting: budgets don't offer any. Budget changes are in
# the subscription Activity Log (platform workspace).
# ---------------------------------------------------------------------

variable "budget_alert_emails" {
  description = "Who gets the budget alert emails. Set in budget.auto.tfvars (gitignored) - see example.tfvars."
  type        = list(string)

  validation {
    condition     = length(var.budget_alert_emails) > 0
    error_message = "Set at least one address in budget.auto.tfvars (see example.tfvars)."
  }
}

locals {
  budget_alert_thresholds = [50, 80, 90] # percent of the monthly amount
}

resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "budget-iaclab-monthly"
  subscription_id = data.azurerm_subscription.current.id
  amount          = 100 # USD per calendar month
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
      contact_emails = var.budget_alert_emails
    }
  }

  # Azure fills in an end date 10 years out when none is given; without
  # this, every plan would show it as a change.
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
