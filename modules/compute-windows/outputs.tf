output "vm_ids" {
  description = "VM resource IDs by host key."
  value       = { for k, vm in azurerm_windows_virtual_machine.this : k => vm.id }
}

output "vm_names" {
  description = "VM names by host key."
  value       = { for k, vm in azurerm_windows_virtual_machine.this : k => vm.name }
}

output "private_ips" {
  description = "Private IP by host key."
  value       = { for k, nic in azurerm_network_interface.this : k => nic.private_ip_address }
}

output "roles_by_key" {
  description = "Role by host key."
  value       = { for k, h in var.hosts : k => h.role }
}

output "dc_private_ip" {
  description = "Static IP of the dc host (the forest root and its DNS server), or null when there is none."
  value       = try(one([for k, h in local.hosts : h.private_ip if h.role == "dc"]), null)
}

output "hosts" {
  description = "Per host: VM name, computer name, private IP, role."
  value = {
    for k, h in local.hosts : k => {
      name          = h.name
      computer_name = h.computer_name
      private_ip    = azurerm_network_interface.this[k].private_ip_address
      role          = h.role
    }
  }
}
