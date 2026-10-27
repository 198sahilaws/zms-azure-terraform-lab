# Flat four-tier VNet, ported from the AWS `network` module.
#
# What changes from AWS:
#   - One subnet per tier, not one per AZ per tier. Azure subnets span the
#     region; zones are a property of the VM. The cidrsubnet offsets
#     (0, 10, 20, 30) are unchanged, so the address plan is the same.
#   - No internet gateway and no route tables. Azure system routes already
#     cover intra-VNet traffic and default egress; outbound is via the NAT
#     Gateway attached to every subnet.
#   - default_outbound_access_enabled = false on every subnet, so egress does
#     not depend on which API version the provider happens to use.
#   - No VPC endpoints. ARM and Key Vault traffic leaves through the NAT
#     Gateway; nothing needs a private path for the lab.
#
# Security model: deliberately flat, as on AWS. Every NSG keeps the Azure
# default rule AllowVnetInBound (priority 65000), which is the Azure form of
# the AWS "all protocols from the VPC CIDR" workload security group. The only
# custom rule is on the public subnet, for the bastions. Do not "fix" the
# private NSGs; the flat model is a teaching choice.

locals {
  tier_offsets = {
    "public"      = 0
    "private-app" = 10
    "private-eks" = 20
    "management"  = 30
  }

  tier_overrides = {
    "public"      = var.public_subnet_cidr
    "private-app" = var.private_app_subnet_cidr
    "private-eks" = var.private_eks_subnet_cidr
    "management"  = var.management_subnet_cidr
  }

  # The four tiers plus any extra_subnets (e.g. the "client" and "infra"
  # subnets of web-app and web-app-adds). Every entry is treated alike below:
  # its own NSG with the flat AllowVnetInBound default, and the NAT Gateway.
  tiers = merge(
    {
      for tier, offset in local.tier_offsets :
      tier => coalesce(local.tier_overrides[tier], cidrsubnet(var.vnet_cidr, var.subnet_newbits, offset))
      if tier != "private-eks" || var.create_private_eks_subnet
    },
    {
      for name, s in var.extra_subnets :
      name => s.cidr != null ? s.cidr : cidrsubnet(var.vnet_cidr, var.subnet_newbits, s.offset)
    },
  )
}

# Plan-time guard for overrides (management_subnet_cidr, extra_subnets with a
# cidr, a deployment's client_subnet_cidr / infra_subnet_cidr). Without it a
# block outside the VNet, or one overlapping another subnet, passes plan and
# fails part-way through apply. Two blocks overlap exactly when their network
# addresses agree under the shorter of their two prefixes.
locals {
  vnet_prefix = tonumber(split("/", var.vnet_cidr)[1])
  subnet_list = [for name, cidr in local.tiers : {
    name   = name
    net    = cidrhost(cidr, 0)
    prefix = tonumber(split("/", cidr)[1])
  }]
  subnets_outside_vnet = [
    for s in local.subnet_list : s.name
    if s.prefix < local.vnet_prefix || cidrhost("${s.net}/${local.vnet_prefix}", 0) != cidrhost(var.vnet_cidr, 0)
  ]
  overlapping_subnets = flatten([
    for i, a in local.subnet_list : [
      for j, b in local.subnet_list : "${a.name} and ${b.name}"
      if i < j && cidrhost("${a.net}/${min(a.prefix, b.prefix)}", 0) == cidrhost("${b.net}/${min(a.prefix, b.prefix)}", 0)
    ]
  ])
}

resource "azurerm_virtual_network" "this" {
  name                = "${var.base_name}-vnet-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.vnet_cidr]
  dns_servers         = var.dns_servers
  tags                = var.tags

  lifecycle {
    precondition {
      condition     = length(local.subnets_outside_vnet) == 0
      error_message = "Subnets outside vnet_cidr (${var.vnet_cidr}): ${join(", ", [for n in local.subnets_outside_vnet : "${n} ${local.tiers[n]}"])}."
    }
    precondition {
      condition     = length(local.overlapping_subnets) == 0
      error_message = "Overlapping subnets: ${join("; ", local.overlapping_subnets)}. Subnets: ${jsonencode(local.tiers)}."
    }
  }
}

# Standalone subnet resources (never inline subnet blocks on the VNet; the
# provider warns that mixing the two overwrites subnets).
resource "azurerm_subnet" "this" {
  for_each = local.tiers

  name                            = "${var.base_name}-snet-${each.key}"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.this.name
  address_prefixes                = [each.value]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "this" {
  for_each = local.tiers

  name                = "${var.base_name}-nsg-${each.key}-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name

  # Subnets cannot carry tags in Azure, so the AWS subnet Tier tag lives on
  # the subnet's NSG instead. Decorative, as on AWS.
  tags = merge(var.tags, { Tier = each.key })

  dynamic "security_rule" {
    for_each = each.key == "public" ? [1] : []

    content {
      name                       = "allow-bastion-admin-inbound"
      description                = "SSH and RDP to the bastions from bastion_allowed_cidrs only"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_ranges    = ["22", "3389"]
      source_address_prefixes    = var.bastion_allowed_cidrs
      destination_address_prefix = each.value
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = local.tiers

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

# ---------------------------------------------------------------------------
# Egress: one NAT Gateway for the whole VNet (the AWS deployments all ran
# single_nat_gateway = true). Regional, no zone pinning.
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

  name                    = "${var.base_name}-natgw-${var.suffix}"
  location                = var.location
  resource_group_name     = var.resource_group_name
  sku_name                = var.nat_gateway_sku
  idle_timeout_in_minutes = var.nat_idle_timeout_minutes
  tags                    = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "this" {
  count = var.enable_nat_gateway ? 1 : 0

  nat_gateway_id       = azurerm_nat_gateway.this[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

# Every subnet, the public tier included. A bastion's own public IP still
# accepts inbound connections; NAT Gateway takes over only new outbound flows.
resource "azurerm_subnet_nat_gateway_association" "this" {
  for_each = var.enable_nat_gateway ? local.tiers : {}

  subnet_id      = azurerm_subnet.this[each.key].id
  nat_gateway_id = azurerm_nat_gateway.this[0].id
}
