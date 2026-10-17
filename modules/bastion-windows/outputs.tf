output "vm_name" {
  description = "Windows bastion VM name."
  value       = azurerm_windows_virtual_machine.this.name
}

output "public_ip" {
  description = "Public IP, or null when create_public_ip is false."
  value       = one(azurerm_public_ip.this[*].ip_address)
}

output "private_ip" {
  description = "Private IP."
  value       = azurerm_network_interface.this.private_ip_address
}
