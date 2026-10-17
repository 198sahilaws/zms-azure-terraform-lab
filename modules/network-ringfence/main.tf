# One VNet split into a shared admin block and 2-3 environment rings,
# ported from the AWS `network-ringfence` module. Same address plan, same
# flat routing (every ring can route to every other ring), and the fence is
# entirely in the NSGs.
#
# THE INVERSION (source doc section 19, item 4). On AWS the fence worked by
# omission: a ring's security groups admitted only that ring's /20 plus the
# shared /24s, and everything else was denied implicitly. Azure NSGs start
# with AllowVnetInBound (priority 65000), which admits the whole VNet before
# the implicit deny. So each ring NSG must deny the VNet explicitly:
#
#   100  Allow  from this ring's /20           (all ports, as on AWS)
#   110  Allow  from the shared public and management /24s
#             (the AWS trusted_cidrs: bastion and control node)
#   4000 Deny   from the whole VNet            (every other ring)
#   65000 AllowVnetInBound (Azure default, now unreachable from the VNet)
#
# The fence is inbound-only and inter-ring only, as on AWS: inside a ring all
# four tiers accept all ports from each other.
#
# Differences from AWS: one subnet per tier per ring (Azure subnets are not
# zone-scoped, so az_count is gone); one NSG per ring shared by its four tier
# subnets (the rules are identical per tier); subnets cannot be tagged, so
# AppEnv and Tier go on the NSGs and route tables.

locals {
  tiers = ["web", "middleware", "db", "client"]

  shared_cidr     = cidrsubnet(var.vnet_cidr, 4, 0)
  public_cidr     = cidrsubnet(local.shared_cidr, 4, 0)
  management_cidr = cidrsubnet(local.shared_cidr, 4, 8)

  rings = { for i, env in var.environments : env => cidrsubnet(var.vnet_cidr, 4, i + 1) }

  ring_subnets = merge([
    for env, ring_cidr in local.rings : {
      for ti, tier in local.tiers : "${env}-${tier}" => {
        env  = env
        tier = tier
        cidr = cidrsubnet(ring_cidr, 4, ti)
      }
    }
  ]...)

  shared_subnets = {
    "public"     = local.public_cidr
    "management" = local.management_cidr
  }

  all_subnets = merge(local.shared_subnets, { for k, s in local.ring_subnets : k => s.cidr })
}

resource "azurerm_virtual_network" "this" {
  name                = "${var.base_name}-vnet-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.vnet_cidr]
  dns_servers         = var.dns_servers
  tags                = var.tags
}

resource "azurerm_subnet" "this" {
  for_each = local.all_subnets

  name                            = "${var.base_name}-snet-${each.key}"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [each.value]
  default_outbound_access_enabled = false
}

# ---------------------------------------------------------------------------
# NSGs
# ---------------------------------------------------------------------------

resource "azurerm_network_security_group" "public" {
  name                = "${var.base_name}-nsg-public-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = merge(var.tags, { Tier = "public", AppEnv = "shared" })

  security_rule {
    name                       = "allow-bastion-admin-inbound"
    description                = "SSH and RDP to the bastions from bastion_allowed_cidrs only"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["22", "3389"]
    source_address_prefixes    = var.bastion_allowed_cidrs
    destination_address_prefix = local.public_cidr
  }
}

resource "azurerm_network_security_group" "management" {
  name                = "${var.base_name}-nsg-management-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = merge(var.tags, { Tier = "management", AppEnv = "shared" })
}

resource "azurerm_network_security_group" "ring" {
  for_each = local.rings

  name                = "${var.base_name}-nsg-ring-${each.key}-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = merge(var.tags, { AppEnv = each.key })

  security_rule {
    name                       = "allow-ring-${each.key}"
    description                = "All traffic from inside the ${each.key} ring"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = each.value
    destination_address_prefix = each.value
  }

  security_rule {
    name                       = "allow-shared-admin"
    description                = "Bastion and control node subnets (the AWS trusted_cidrs)"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefixes    = [local.public_cidr, local.management_cidr]
    destination_address_prefix = each.value
  }

  security_rule {
    name                       = "deny-other-rings"
    description                = "The fence: overrides AllowVnetInBound for the rest of the VNet"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = var.vnet_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "public" {
  subnet_id                 = azurerm_subnet.this["public"].id
  network_security_group_id = azurerm_network_security_group.public.id
}

resource "azurerm_subnet_network_security_group_association" "management" {
  subnet_id                 = azurerm_subnet.this["management"].id
  network_security_group_id = azurerm_network_security_group.management.id
}

resource "azurerm_subnet_network_security_group_association" "ring" {
  for_each = local.ring_subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.ring[each.value.env].id
}

# ---------------------------------------------------------------------------
# Per-ring route tables: empty by default (system routes plus the NAT
# Gateway); a ring in blocked_egress_rings gets 0.0.0.0/0 -> None, which
# drops its internet traffic while the more specific VNet route keeps
# intra-VNet traffic flowing.
# ---------------------------------------------------------------------------

resource "azurerm_route_table" "ring" {
  for_each = local.rings

  name                          = "${var.base_name}-rt-ring-${each.key}-${var.suffix}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  bgp_route_propagation_enabled = false
  tags                          = merge(var.tags, { AppEnv = each.key })

  dynamic "route" {
    for_each = contains(var.blocked_egress_rings, each.key) ? [1] : []
    content {
      name           = "blackhole-internet"
      address_prefix = "0.0.0.0/0"
      next_hop_type  = "None"
    }
  }
}

resource "azurerm_subnet_route_table_association" "ring" {
  for_each = local.ring_subnets

  subnet_id      = azurerm_subnet.this[each.key].id
  route_table_id = azurerm_route_table.ring[each.value.env].id
}

# ---------------------------------------------------------------------------
# Egress: one NAT Gateway for every subnet.
# ---------------------------------------------------------------------------

resource "azurerm_public_ip" "nat" {
  count = var.enable_nat_gateway ? 1 : 0

  name                = "${var.base_name}-pip-natgw-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = var.nat_gateway_sku
  tags                = var.tags
}

resource "azurerm_nat_gateway" "this" {
  count = var.enable_nat_gateway ? 1 : 0

  name                = "${var.base_name}-natgw-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = var.nat_gateway_sku
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  count = var.enable_nat_gateway ? 1 : 0

  nat_gateway_id       = azurerm_nat_gateway.this[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "this" {
  for_each = var.enable_nat_gateway ? local.all_subnets : {}

  subnet_id      = azurerm_subnet.this[each.key].id
  nat_gateway_id = azurerm_nat_gateway.this[0].id
}
