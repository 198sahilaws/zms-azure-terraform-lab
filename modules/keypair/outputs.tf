output "private_key_pem" {
  description = "PEM-encoded private key. Feeds the ssh_private_key field of the consolidated secret."
  value       = tls_private_key.this.private_key_pem
  sensitive   = true
}

output "public_key_openssh" {
  description = "OpenSSH public key for admin_ssh_key on Linux VMs."
  value       = tls_private_key.this.public_key_openssh
}

output "key_name" {
  description = "The key name passed in."
  value       = var.key_name
}

output "private_key_path" {
  description = "Path of the local .pem file, or null when write_private_key_file is false."
  value       = var.write_private_key_file ? abspath(local.key_path) : null
}
