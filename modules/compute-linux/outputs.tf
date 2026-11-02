output "vm_ids" {
  description = "VM resource IDs by host key."
  value       = { for k, vm in azurerm_linux_virtual_machine.this : k => vm.id }
}

output "vm_names" {
  description = "VM names by host key."
  value       = { for k, vm in azurerm_linux_virtual_machine.this : k => vm.name }
}

output "private_ips" {
  description = "Primary private IP by host key. Ansible addresses hosts by this IP."
  value       = { for k, nic in azurerm_network_interface.this : k => nic.private_ip_address }
}

output "roles_by_key" {
  description = "Role by host key. Known at plan time, so callers can build plan-time DNS record keys from it (as estate-ringfenced did on AWS)."
  value       = { for k, h in var.hosts : k => h.role }
}

output "hosts" {
  description = "Per host: name, private IP, distro, version, role and login user."
  value = {
    for k, h in local.hosts : k => {
      name           = h.name
      private_ip     = azurerm_network_interface.this[k].private_ip_address
      distro         = h.distro
      os_version     = coalesce(h.os_version, "24.04") # Ubuntu may omit it (24.04); rhel and sles always set it
      role           = h.role
      admin_username = h.admin
    }
  }
}
