# A deliberately smaller set than the 51 AWS outputs: SSM- and IAM-specific
# outputs have no counterpart, and the per-host maps replace per-module lists.

output "environment" {
  value = module.naming.environment
}

output "suffix" {
  value = module.naming.suffix
}

output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "location" {
  value = azurerm_resource_group.this.location
}

output "tags" {
  value = module.naming.tags
}

# Network
output "vnet_id" {
  value = module.network.vnet_id
}

output "vnet_guid" {
  value = module.network.vnet_guid
}

output "vnet_name" {
  value = module.network.vnet_name
}

output "subnet_ids" {
  value = module.network.subnet_ids
}

output "subnet_cidrs" {
  value = module.network.subnet_cidrs
}

output "nat_public_ip" {
  value = module.network.nat_public_ip
}

# Identity and secrets
output "key_vault_name" {
  value = module.secrets.key_vault_name
}

output "secret_name" {
  value = module.secrets.secret_name
}

output "secret_keys" {
  value = module.secrets.secret_keys
}

output "control_identity_client_id" {
  value = module.identity.control_client_id
}

output "control_principal_id" {
  value = module.identity.control_principal_id
}

output "private_key_path" {
  value = module.keypair.private_key_path
}

output "public_key_openssh" {
  value = module.keypair.public_key_openssh
}

# Compute
output "control_node" {
  value = var.enable_ansible_control ? {
    name       = one(module.ansible_control[*].vm_name)
    private_ip = one(module.ansible_control[*].private_ip)
  } : null
}

output "linux_hosts" {
  value = module.linux.hosts
}

output "windows_hosts" {
  value = module.windows.hosts
}

output "windows_vm_names" {
  value = module.windows.vm_names
}

output "dc_private_ip" {
  value = module.windows.dc_private_ip
}

output "bastion_public_ip" {
  value = one(module.bastion[*].public_ip)
}

output "bastion_admin_username" {
  value = one(module.bastion[*].admin_username)
}

output "windows_bastion_public_ip" {
  value = one(module.bastion_windows[*].public_ip)
}

# Private (public-subnet) IPs of the bastions; null when that bastion is not
# built. The bastion modules already export private_ip, the estate just never
# surfaced it.
output "bastion_private_ip" {
  value = one(module.bastion[*].private_ip)
}

output "windows_bastion_private_ip" {
  value = one(module.bastion_windows[*].private_ip)
}

# DNS
output "private_dns_zone_name" {
  value = one(module.dns[*].zone_name)
}

output "dns_aliases" {
  value = try(module.dns[0].a_record_fqdns, {})
}

output "connection_details" {
  description = "Also written to connection-details.txt in the deployment directory."
  value       = local.connection_details
}

output "instances" {
  description = "Every VM this estate builds, with its resolved size and zone (null = no zone)."
  value = merge(
    { for k, h in local.linux_hosts : k => { os = "linux", size = h.size, zone = h.zone } },
    { for k, h in local.windows_hosts : k => { os = "windows", size = h.size, zone = h.zone } },
    var.enable_ansible_control ? { ansible_control = { os = "linux", size = local.infra.ansible_control.size, zone = local.infra.ansible_control.zone } } : {},
    var.create_linux_bastion ? { bastion = { os = "linux", size = local.infra.bastion.size, zone = local.infra.bastion.zone } } : {},
    var.create_windows_bastion ? { windows_bastion = { os = "windows", size = local.infra.windows_bastion.size, zone = local.infra.windows_bastion.zone } } : {},
  )
}
