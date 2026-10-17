output "key_vault_id" {
  description = "Resource ID of the vault."
  value       = azurerm_key_vault.this.id
}

output "key_vault_name" {
  description = "Vault name. Written to estate.env for the Ansible lookup."
  value       = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "Vault URI, e.g. https://<name>.vault.azure.net/."
  value       = azurerm_key_vault.this.vault_uri
}

output "secret_name" {
  description = "Name of the consolidated secret. Written to estate.env for the Ansible lookup."
  value       = var.secret_name
}

output "secret_versionless_id" {
  description = "Versionless ID of the secret. Null when populate_ansible_secret is false."
  value       = one(azurerm_key_vault_secret.ansible_credentials[*].versionless_id)
}

output "secret_keys" {
  description = "The JSON keys inside the secret, for documentation and checks."
  value       = local.ansible_credential_keys
}
