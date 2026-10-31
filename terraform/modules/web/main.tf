# Web (stage 07, design sections 3, 8 and 9): one environment's App Service
# plan and its review app. Inbound (decision D2, superseded for prod and
# prod-dr by showcase S-5): the main site admits the owner's address and the
# agent subnet of the app's region - and anyone, where public_access is true
# (prod and prod-dr); the deployment (SCM) site admits only that agent
# subnet, always. The app holds no secret at all; the pipeline deploys
# its package with its own identity (publishing basic authentication off).

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

locals {
  admin_ip       = trimspace(var.admin_ip_address)
  admin_ip_valid = nonsensitive(!contains(["", "none"], lower(local.admin_ip)))
  free_tier      = var.sku_name == "F1"

  tags = {
    workload            = var.workload_name
    environment         = var.environment
    purpose             = "review-app"
    managedBy           = "terraform"
    repo                = "azure-iac-lab"
    data_classification = var.data_classification
  }
}

resource "azurerm_service_plan" "this" {
  #checkov:skip=CKV_AZURE_212:One instance: a lab budget (F1, free, since wind-down W-5; B1 before); the DR region's cold plan is the resilience (design section 10)
  #checkov:skip=CKV_AZURE_225:Zone redundancy needs Premium v3 (three instances); not within the $100 budget
  #checkov:skip=CKV_AZURE_211:Lab budget (design section 15; ADR-0016): F1 in prod since wind-down W-5 (and in test until W-4), B1 in prod-dr; Premium plans are outside the $100 credit
  name                = "asp-${var.workload_name}-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = var.sku_name
  tags                = local.tags
}

resource "azurerm_linux_web_app" "review" {
  #checkov:skip=CKV_AZURE_17:Client certificates: the personas are simulated (no app registrations in the tenant); inbound is restricted to the owner's address and the agent subnet (design section 13)
  #checkov:skip=CKV_AZURE_13:App Service authentication needs an app registration, which the tenant forbids; simulated personas instead (STMT-REAL-SIMULATED, design section 13)
  #checkov:skip=CKV_AZURE_222:Public endpoint kept: prod and prod-dr serve the public showcase (public_access, ADR-0015, S-5); test closes it with access restrictions (default Deny)
  #checkov:skip=CKV_AZURE_88:No Azure Files mount: the package runs read-only from WEBSITE_RUN_FROM_PACKAGE, and documents live in the matter account
  #checkov:skip=CKV_AZURE_214:Always on is set for every tier but F1 (prod since wind-down W-5, ADR-0016), which can't keep an app always on; prod-dr's B1 has it
  #checkov:skip=CKV_AZURE_16:Microsoft Entra ID registration (app registrations) is forbidden in the tenant; the app's own managed identity is used for Azure access
  name                = "app-${var.workload_name}-review-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.this.id

  https_only                                     = true
  client_affinity_enabled                        = false
  public_network_access_enabled                  = true
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false

  # Prod: the review app's own user-assigned identity (tier 0 created it
  # and granted its roles). Test reaches nothing in Azure, so its identity
  # is system-assigned and holds no role.
  identity {
    type         = var.user_assigned_identity_id == null ? "SystemAssigned" : "UserAssigned"
    identity_ids = var.user_assigned_identity_id == null ? null : [var.user_assigned_identity_id]
  }

  # VNet integration (prod): outbound leaves from subnet-app, whose NSG
  # allows only SQL and Storage (design section 8).
  virtual_network_subnet_id = var.integration_subnet_id

  app_settings = merge({
    # The package is mounted read-only, exactly as built and tested.
    WEBSITE_RUN_FROM_PACKAGE       = "1"
    SCM_DO_BUILD_DURING_DEPLOYMENT = "false"
  }, var.app_settings)

  logs {
    detailed_error_messages = true
    failed_request_tracing  = true
    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 35
      }
    }
  }

  site_config {
    always_on                         = coalesce(var.always_on, !local.free_tier) # F1 can't keep an app always on
    ftps_state                        = "Disabled"
    http2_enabled                     = true
    minimum_tls_version               = "1.2"
    scm_minimum_tls_version           = "1.2"
    remote_debugging_enabled          = false
    health_check_path                 = "/health"
    health_check_eviction_time_in_min = 10
    vnet_route_all_enabled            = var.integration_subnet_id != null
    app_command_line                  = "node src/server.ts"

    application_stack {
      node_version = "24-lts"
    }

    # Main site: the owner's address and the agent subnet - and, with
    # public_access (prod and prod-dr since showcase S-5), anyone: the
    # default becomes Allow. The two rules stay, naming who was admitted
    # before, and take over again if the door is closed.
    ip_restriction_default_action = var.public_access ? "Allow" : "Deny"
    dynamic "ip_restriction" {
      for_each = local.admin_ip_valid ? [local.admin_ip] : []
      content {
        name       = "allow-admin-pc"
        priority   = 100
        action     = "Allow"
        ip_address = "${ip_restriction.value}/32"
      }
    }
    dynamic "ip_restriction" {
      for_each = var.agent_subnet_id == null ? [] : [var.agent_subnet_id]
      content {
        name                      = "allow-agents"
        priority                  = 200
        action                    = "Allow"
        virtual_network_subnet_id = ip_restriction.value
      }
    }

    # Deployment (SCM) site: the pipeline's agents only - or, with no agent
    # subnet (the teardown, 2026-10-31: the agent VNets are destroyed), no one.
    scm_use_main_ip_restriction       = false
    scm_ip_restriction_default_action = "Deny"
    dynamic "scm_ip_restriction" {
      for_each = var.agent_subnet_id == null ? [] : [var.agent_subnet_id]
      content {
        name                      = "allow-agents"
        priority                  = 200
        action                    = "Allow"
        virtual_network_subnet_id = scm_ip_restriction.value
      }
    }
  }

  tags = local.tags
}

# Everything the app and App Service log (design section 12, pre-approved):
# requests, the app's audit events (standard output), sign-ins to the SCM
# site, access-restriction decisions and platform events.
resource "azurerm_monitor_diagnostic_setting" "review" {
  name                       = "diag-to-log-${var.workload_name}-${var.environment}-${var.location_short}"
  target_resource_id         = azurerm_linux_web_app.review.id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  enabled_log { category = "AppServiceHTTPLogs" }
  enabled_log { category = "AppServiceConsoleLogs" }
  enabled_log { category = "AppServiceAppLogs" }
  enabled_log { category = "AppServiceAuditLogs" }
  enabled_log { category = "AppServiceIPSecAuditLogs" }
  enabled_log { category = "AppServicePlatformLogs" }
}
