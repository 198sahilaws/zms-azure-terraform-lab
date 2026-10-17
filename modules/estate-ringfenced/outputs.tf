output "environment" {
  value = module.naming.environment
}

output "suffix" {
  value = module.naming.suffix
}

output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "vnet_name" {
  value = module.network.vnet_name
}

output "subnet_cidrs" {
  value = module.network.subnet_cidrs
}

output "ring_cidrs" {
  value = module.network.ring_cidrs
}

output "shared_cidrs" {
  value = module.network.shared_cidrs
}

output "nat_public_ip" {
  value = module.network.nat_public_ip
}

output "key_vault_name" {
  value = module.secrets.key_vault_name
}

output "secret_name" {
  value = module.secrets.secret_name
}

output "control_node" {
  value = var.enable_ansible_control ? {
    name       = one(module.ansible_control[*].vm_name)
    private_ip = one(module.ansible_control[*].private_ip)
  } : null
}

output "ring_hosts" {
  description = "Per host (<ring>-<tier>): name, IP, distro, role, login user."
  value       = module.rings.hosts
}

output "ring_vm_names" {
  value = module.rings.vm_names
}

output "bastion_public_ip" {
  value = one(module.bastion[*].public_ip)
}

output "private_dns_zone_name" {
  value = one(module.dns[*].zone_name)
}

output "private_key_path" {
  value = module.keypair.private_key_path
}

output "connection_details" {
  value = local.connection_details
}

output "windows_bastion_public_ip" {
  value = one(module.bastion_windows[*].public_ip)
}

output "instances" {
  description = "Every VM this estate builds, with its resolved size and zone (null = no zone)."
  value = merge(
    { for k, h in local.ring_hosts : k => { os = "linux", size = h.size, zone = h.zone } },
    var.enable_ansible_control ? { ansible_control = { os = "linux", size = local.infra.ansible_control.size, zone = local.infra.ansible_control.zone } } : {},
    var.create_linux_bastion ? { bastion = { os = "linux", size = local.infra.bastion.size, zone = local.infra.bastion.zone } } : {},
    var.create_windows_bastion ? { windows_bastion = { os = "windows", size = local.infra.windows_bastion.size, zone = local.infra.windows_bastion.zone } } : {},
  )
}
