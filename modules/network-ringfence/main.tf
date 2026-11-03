# One VNet split into a shared admin block and 2-3 environment rings,
# ported from the AWS `network-ringfence` module. Same address plan and
# flat routing (every ring can route to every other ring).
#
# NO NETWORK FENCE (changed 2026-11-03). Every ring NSG keeps only Azure's
# default rules, so AllowVnetInBound (priority 65000) admits the whole VNet:
# every ring accepts all ports from every other ring, the shared bastion and
# control node, exactly like the flat subnets of the other deployments.
# Separating the rings is left to a host-level policy (ZMS microsegmentation)
# rather than to the NSGs. Until 2026-11-03 each ring NSG denied the rest of
# the VNet at priority 4000 (allow own /20 at 100, shared /24s at 110).
#
# The rings stay distinct where it still matters: one /20 and one subnet per
# tier per ring, one NSG and one route table per ring (so per-ring rules or
# blocked_egress_rings can be added without re-plumbing), and the AppEnv tag
# that Ansible uses to keep each ring's application wired to itself.
#
# Differences from AWS: one subnet per tier per ring (Azure subnets are not
# zone-scoped, so az_count is gone); one NSG per ring shared by its four tier
# subnets; subnets cannot be tagged, so AppEnv and Tier go on the NSGs and
# route tables.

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

  # No custom rules: the ring is open to the whole VNet through Azure's
  # default AllowVnetInBound, like every other subnet. An explicit empty list,
  # not an omitted block: security_rule is optional AND computed in azurerm,
  # so leaving it out would keep any rules a previous apply created.
  security_rule = []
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
