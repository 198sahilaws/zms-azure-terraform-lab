output "vnet_id" {
  description = "VNet resource ID."
  value       = azurerm_virtual_network.this.id
}

output "vnet_guid" {
  description = "VNet resource GUID (the portal's \"VNet ID\" / az network vnet show resourceGuid), as opposed to the ARM resource ID in vnet_id."
  value       = azurerm_virtual_network.this.guid
}

output "vnet_name" {
  description = "VNet name."
  value       = azurerm_virtual_network.this.name
}

output "vnet_cidr" {
  description = "VNet address space."
  value       = var.vnet_cidr
}

output "subnet_ids" {
  description = "Subnet IDs by name: public, private-app, private-eks (if created), management, plus any extra_subnets."
  value       = { for tier, s in azurerm_subnet.this : tier => s.id }
}

output "subnet_cidrs" {
  description = "Subnet CIDRs by name (the tiers plus any extra_subnets)."
  value       = local.tiers
}

output "public_subnet_id" {
  description = "Public tier subnet (bastions)."
  value       = azurerm_subnet.this["public"].id
}

output "private_app_subnet_id" {
  description = "Private-app tier subnet (workloads)."
  value       = azurerm_subnet.this["private-app"].id
}

output "private_eks_subnet_id" {
  description = "Private-eks tier subnet, or null when not created."
  value       = try(azurerm_subnet.this["private-eks"].id, null)
}

output "management_subnet_id" {
  description = "Management tier subnet (the Ansible control node, unless the estate sets control_subnet)."
  value       = azurerm_subnet.this["management"].id
}

output "nsg_ids" {
  description = "Subnet NSG IDs by tier."
  value       = { for tier, n in azurerm_network_security_group.this : tier => n.id }
}

output "nat_gateway_id" {
  description = "NAT Gateway ID, or null when disabled."
  value       = one(azurerm_nat_gateway.this[*].id)
}

output "nat_public_ip" {
  description = "Egress IP for every subnet, or null when the NAT Gateway is disabled. Use it if you later restrict Key Vault or other services by source IP."
  value       = one(azurerm_public_ip.nat[*].ip_address)
}
