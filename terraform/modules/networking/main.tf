# Two VNets (Virtual Networks), peered directly to each other - not a
# hub-spoke chain. DMZ (Demilitarized Zone) holds anything internet-
# facing; internal holds the App and Data tiers as separate subnets.
# No firewall/NVA (Network Virtual Appliance) yet - Network Security
# Groups (NSGs) are the only enforcement layer for now. See
# terraform/modules/networking/README.md for the full design reasoning,
# including exactly how to add a firewall later without restructuring
# this.

resource "azurerm_virtual_network" "dmz" {
  name                = "vnet-${var.workload_name}-dmz-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.dmz_vnet_cidr]
  tags                = local.common_tags
}

resource "azurerm_subnet" "dmz" {
  name                 = "subnet-dmz"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.dmz.name
  address_prefixes     = [var.dmz_subnet_cidr]
}

resource "azurerm_virtual_network" "internal" {
  name                = "vnet-${var.workload_name}-internal-${var.environment}-${var.location_short}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = [var.internal_vnet_cidr]
  tags                = local.common_tags
}

resource "azurerm_subnet" "app" {
  name                 = "subnet-app"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.internal.name
  address_prefixes     = [var.app_subnet_cidr]

  # Service endpoint: traffic from this subnet to Azure SQL travels over
  # Azure's backbone and carries the subnet's identity, which the SQL
  # server's virtual network rule (allow-subnet-app) admits. Free. With
  # App Service integration (stage 07), also the cross-region storage
  # endpoint: the matter account's firewall admits the subnet by it.
  service_endpoints = var.app_service_integration ? ["Microsoft.Sql", "Microsoft.Storage.Global"] : ["Microsoft.Sql"]

  # Stage 07: the review app's virtual network integration needs the
  # subnet delegated to App Service (in place: the subnet is empty).
  dynamic "delegation" {
    for_each = var.app_service_integration ? [1] : []
    content {
      name = "app-service"
      service_delegation {
        name    = "Microsoft.Web/serverFarms"
        actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
      }
    }
  }
}

resource "azurerm_subnet" "data" {
  name                 = "subnet-data"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.internal.name
  address_prefixes     = [var.data_subnet_cidr]

  # By default Azure ignores NSGs for private endpoint traffic. "Enabled"
  # makes nsg-data apply to the private endpoints that will live here
  # (prod's SQL private endpoint, stage 07), so AllowFromAppOnDbPort and
  # DenyAllInbound keep meaning what they say.
  private_endpoint_network_policies = "Enabled"
}

# ---------------------------------------------------------------------
# Peering. Direct DMZ <-> internal, so there's no transitive-routing
# problem to solve (that only bites you with 3+ VNets in a chain).
# allow_forwarded_traffic is deliberately false: there's no NVA in
# either VNet forwarding anything yet. Flip both to true the day a
# firewall/NVA is introduced between them - see the module README.
# ---------------------------------------------------------------------

resource "azurerm_virtual_network_peering" "dmz_to_internal" {
  name                      = "peer-dmz-to-internal-${var.environment}"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.dmz.name
  remote_virtual_network_id = azurerm_virtual_network.internal.id

  allow_virtual_network_access = true
  allow_forwarded_traffic      = false
  allow_gateway_transit        = false
  use_remote_gateways          = false
}

resource "azurerm_virtual_network_peering" "internal_to_dmz" {
  name                      = "peer-internal-to-dmz-${var.environment}"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.internal.name
  remote_virtual_network_id = azurerm_virtual_network.dmz.id

  allow_virtual_network_access = true
  allow_forwarded_traffic      = false
  allow_gateway_transit        = false
  use_remote_gateways          = false
}

# ---------------------------------------------------------------------
# NSGs. IMPORTANT: Azure's default NSG rules (AllowVnetInBound /
# AllowVnetOutBound, priority 65000) permit ALL traffic between peered
# VNets out of the box - peering alone does not give you tiered
# isolation. Every NSG below needs an explicit "deny everything else"
# rule (priority 4096, the lowest-precedence custom slot) to actually
# override that default; without it, the specific allow rules would be
# additive on top of a permissive default, not a replacement for it.
# ---------------------------------------------------------------------

resource "azurerm_network_security_group" "dmz" {
  name                = "nsg-dmz-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = local.common_tags

  security_rule {
    name                       = "AllowHttpsFromInternet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
    source_address_prefix      = "Internet"
    destination_address_prefix = var.dmz_subnet_cidr
  }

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

  security_rule {
    name                       = "AllowAppTierOutbound"
    priority                   = 100
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.app_port)
    source_address_prefix      = var.dmz_subnet_cidr
    destination_address_prefix = var.app_subnet_cidr
  }

  security_rule {
    name                       = "DenyAllOutbound"
    priority                   = 4096
    direction                  = "Outbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "app" {
  name                = "nsg-app-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = local.common_tags

  security_rule {
    name                       = "AllowFromDmzOnAppPort"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.app_port)
    source_address_prefix      = var.dmz_subnet_cidr
    destination_address_prefix = var.app_subnet_cidr
  }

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

  security_rule {
    name                       = "AllowDataTierOutbound"
    priority                   = 100
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.db_port)
    source_address_prefix      = var.app_subnet_cidr
    destination_address_prefix = var.data_subnet_cidr
  }

  # Azure SQL's public endpoint, reached over subnet-app's Microsoft.Sql
  # service endpoint. The destination is a service tag - Azure's own,
  # automatically maintained list of Azure SQL's addresses in this
  # region - so the rule stays correct as those addresses change.
  # Ports: the gateway (1433) AND 11000-11999. Inside Azure, SQL's default
  # "Redirect" connection policy hands the client to the database's own
  # node on a port in that range after the gateway login - without it the
  # login succeeds and the session then times out (drill #20261025.16:
  # "Failed to connect to ...:11014 (redirected from ...:1433)"). Prod's
  # app uses the private endpoint, which needs only 1433 (rule above).
  security_rule {
    name                       = "AllowSqlServiceOutbound"
    priority                   = 110
    direction                  = "Outbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = [tostring(var.db_port), "11000-11999"]
    source_address_prefix      = var.app_subnet_cidr
    destination_address_prefix = "Sql.${local.service_tag_region}"
  }

  # Stage 07: the integrated review app reads and writes matter documents
  # in Azure Storage (443) - by service tag, like the SQL rule above.
  dynamic "security_rule" {
    for_each = var.app_storage_outbound == null ? [] : [var.app_storage_outbound]
    content {
      name                       = security_rule.value.name
      priority                   = 120
      direction                  = "Outbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "443"
      source_address_prefix      = var.app_subnet_cidr
      destination_address_prefix = security_rule.value.service_tag
    }
  }

  # Showcase S-4a: the review app reads its region's public-showcase
  # container (an evidence account) - one more Storage service tag, where
  # the matter account's rule above doesn't already cover that region.
  dynamic "security_rule" {
    for_each = var.app_evidence_outbound == null ? [] : [var.app_evidence_outbound]
    content {
      name                       = security_rule.value.name
      priority                   = 130
      direction                  = "Outbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "443"
      source_address_prefix      = var.app_subnet_cidr
      destination_address_prefix = security_rule.value.service_tag
    }
  }

  security_rule {
    name                       = "DenyAllOutbound"
    priority                   = 4096
    direction                  = "Outbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_security_group" "data" {
  name                = "nsg-data-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = local.common_tags

  security_rule {
    name                       = "AllowFromAppOnDbPort"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = tostring(var.db_port)
    source_address_prefix      = var.app_subnet_cidr
    destination_address_prefix = var.data_subnet_cidr
  }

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

  # No outbound allow rules at all: the Data tier never initiates
  # anything, including to the internet. Return traffic on App's
  # earlier-initiated connection is permitted automatically - NSGs are
  # stateful, so this deny-all-outbound doesn't block responses to
  # inbound requests App already made.
  security_rule {
    name                       = "DenyAllOutbound"
    priority                   = 4096
    direction                  = "Outbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "dmz" {
  subnet_id                 = azurerm_subnet.dmz.id
  network_security_group_id = azurerm_network_security_group.dmz.id
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_subnet_network_security_group_association" "data" {
  subnet_id                 = azurerm_subnet.data.id
  network_security_group_id = azurerm_network_security_group.data.id
}

locals {
  # Regional service tags spell the region differently from `location`
  # ("Sql.WestUS", not "Sql.westus"). Only regions this project uses; any
  # other fails the plan with an "invalid key" error, prompting an entry
  # here rather than silently producing a wrong tag.
  service_tag_region = {
    westus        = "WestUS"
    canadacentral = "CanadaCentral"
  }[var.location]

  common_tags = {
    workload    = var.workload_name
    environment = var.environment
    managedBy   = "terraform"
    repo        = "azure-iac-lab"
    # POL-DATA class: networks hold no data themselves (owner, 2026-10-08).
    data_classification = "internal"
  }
}
