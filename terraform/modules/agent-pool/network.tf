# The pool's own network (stage 08f, owner 2026-10-12): a VNet per region,
# whose one subnet is delegated to Managed DevOps Pools, so the agents run
# in a network this repository controls instead of Microsoft's shared one.
# The point is the firewalls that follow: once every agent comes from these
# subnets, each storage account, Key Vault and SQL server can admit only
# them (and the owner's PC) - free service endpoints instead of private
# endpoints, which would cost about $95/month.
#
# This file builds the network and the pool service's access to it; the
# pool itself (main.tf, subnet_id) moved onto the subnet one pull request
# later, after the role assignments below had taken effect (the stage 08e
# pattern: grant in one deploy, use in the next).
#
# No delete lock on the VNet: Microsoft warns that a failed pool update
# then can't remove its link from the subnet, leaving it stuck
# (InUseSubnetCannotBeDeleted).

resource "azurerm_virtual_network" "agents" {
  name                = "vnet-${var.workload_name}-cicd-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location
  address_space       = [var.vnet_address_space]

  tags = local.tags
}

resource "azurerm_subnet" "agents" {
  name                 = "subnet-agents"
  resource_group_name  = azurerm_resource_group.cicd.name
  virtual_network_name = azurerm_virtual_network.agents.name
  address_prefixes     = [var.agent_subnet_prefix]

  # The agents reach Azure DevOps, Ubuntu's mirrors and Azure's public
  # endpoints through Azure's default outbound access - stated, because new
  # VNets now default to private subnets. A NAT gateway (static outbound
  # IPs) would cost about $37/month per region; nothing here needs a fixed
  # address, since the firewalls admit the subnet itself (owner, 2026-10-12).
  default_outbound_access_enabled = true

  # The traffic the firewalls will admit by subnet: storage in ANY region
  # (Microsoft.Storage.Global - the state primary is in North Central US,
  # and either pool must reach every account during an outage), Key Vault,
  # and SQL (same region only - each region's SQL checks run on its own
  # pool). App Service (Microsoft.Web, stage 07): the review apps' access
  # restrictions admit the agent subnet in their region, for deploys and
  # smoke tests.
  service_endpoints = ["Microsoft.KeyVault", "Microsoft.Sql", "Microsoft.Storage.Global", "Microsoft.Web"]

  # Only Managed DevOps Pools may place machines here.
  delegation {
    name = "managed-devops-pools"

    service_delegation {
      name    = "Microsoft.DevOpsInfrastructure/pools"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# Agents only ever call out (to Azure DevOps and Azure); nothing needs to
# reach them. The explicit deny matches the environments' NSGs and covers
# Azure's own allow-from-VNet and allow-from-load-balancer defaults.
# Outbound stays open (owner, 2026-10-12); narrowing it to service tags is
# a later hardening step.
resource "azurerm_network_security_group" "agents" {
  name                = "nsg-agents-cicd-${var.location_short}"
  resource_group_name = azurerm_resource_group.cicd.name
  location            = azurerm_resource_group.cicd.location

  security_rule {
    name                       = "DenyAllInbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = local.tags
}

resource "azurerm_subnet_network_security_group_association" "agents" {
  subnet_id                 = azurerm_subnet.agents.id
  network_security_group_id = azurerm_network_security_group.agents.id
}

# The pool service (DevOpsInfrastructure) joins the subnet and links it to
# the pool. Microsoft's how-to grants Reader plus Network Contributor on
# the VNet; Network Contributor would let it change anything in the
# network, so it gets Reader plus role-iaclab-mdp-subnet-join - the five
# actions Microsoft lists for the link - defined in tier 0's
# terraform/shared/identity with a fixed ID (stage 08f PR 1).
resource "azurerm_role_assignment" "vnet_reader" {
  scope                = azurerm_virtual_network.agents.id
  role_definition_name = "Reader"
  principal_id         = var.devops_infrastructure_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "subnet_join" {
  scope              = azurerm_virtual_network.agents.id
  role_definition_id = "${data.azurerm_subscription.current.id}/providers/Microsoft.Authorization/roleDefinitions/${var.subnet_join_role_definition_id}"
  principal_id       = var.devops_infrastructure_principal_id
  principal_type     = "ServicePrincipal"
}

# ---------------------------------------------------------------------
# Diagnostic settings (owner's rule: every resource its own; categories
# approved 2026-10-12), to the platform workspace like the pool's own.
# The subnet has no log categories (its changes reach the Activity Log).
# The VNet's traffic itself is recorded by VNet flow logs, which live
# beside each region's Network Watcher in shared/wus and shared/cnc.
# ---------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "agents_vnet" {
  name                       = "diag-to-log-${var.workload_name}-platform-wus"
  target_resource_id         = azurerm_virtual_network.agents.id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "VMProtectionAlerts" # the VNet's only log category: DDoS-style attack alerts on its public IPs
  }
}

resource "azurerm_monitor_diagnostic_setting" "agents_nsg" {
  name                       = "diag-to-log-${var.workload_name}-platform-wus"
  target_resource_id         = azurerm_network_security_group.agents.id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  storage_account_id         = var.archive_storage_account_id

  enabled_log {
    category = "NetworkSecurityGroupEvent" # which rule applied to which subnet/NIC
  }

  enabled_log {
    category = "NetworkSecurityGroupRuleCounter" # how many times each rule matched
  }
}
