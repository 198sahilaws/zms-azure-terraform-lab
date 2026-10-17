output "vm_id" {
  description = "Control node VM ID."
  value       = azurerm_linux_virtual_machine.this.id
}

output "vm_name" {
  description = "Control node VM name (for az vm run-command and serial console)."
  value       = azurerm_linux_virtual_machine.this.name
}

output "private_ip" {
  description = "Control node private IP."
  value       = azurerm_network_interface.this.private_ip_address
}
