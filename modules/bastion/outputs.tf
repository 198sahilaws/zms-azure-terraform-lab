output "vm_name" {
  description = "Bastion VM name."
  value       = azurerm_linux_virtual_machine.this.name
}

output "public_ip" {
  description = "Public IP, or null when create_public_ip is false."
  value       = one(azurerm_public_ip.this[*].ip_address)
}

output "private_ip" {
  description = "Private IP."
  value       = azurerm_network_interface.this.private_ip_address
}

output "admin_username" {
  description = "SSH login user."
  value       = var.admin_username
}
