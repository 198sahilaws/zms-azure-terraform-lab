output "vnet_id" {
  value = azurerm_virtual_network.this.id
}

output "vnet_name" {
  value = azurerm_virtual_network.this.name
}

output "vnet_cidr" {
  value = var.vnet_cidr
}

output "subnet_ids" {
  description = "All subnet IDs: public, management and <ring>-<tier>."
  value       = { for k, s in azurerm_subnet.this : k => s.id }
}

output "subnet_cidrs" {
  description = "All subnet CIDRs: public, management and <ring>-<tier>."
  value       = local.all_subnets
}

output "public_subnet_id" {
  value = azurerm_subnet.this["public"].id
}

output "management_subnet_id" {
  value = azurerm_subnet.this["management"].id
}

output "shared_cidrs" {
  description = "The public and management /24s: the sources every ring trusts."
  value       = [local.public_cidr, local.management_cidr]
}

output "ring_cidrs" {
  description = "Ring /20 by environment."
  value       = local.rings
}

output "ring_tier_subnet_ids" {
  description = "Subnet ID by ring, then tier."
  value = {
    for env in var.environments : env => {
      for tier in local.tiers : tier => azurerm_subnet.this["${env}-${tier}"].id
    }
  }
}

output "tiers" {
  value = local.tiers
}

output "ring_nsg_ids" {
  value = { for env, n in azurerm_network_security_group.ring : env => n.id }
}

output "nat_public_ip" {
  value = one(azurerm_public_ip.nat[*].ip_address)
}
