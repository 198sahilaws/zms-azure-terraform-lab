output "base_name" {
  description = "<prefix>-<environment>, the stem for ordinary resource names."
  value       = local.base_name
}

output "compact_base" {
  description = "<prefix><environment> with no hyphen."
  value       = local.compact_base
}

output "suffix" {
  description = "The suffix passed in, echoed for convenience."
  value       = var.suffix
}

output "environment" {
  description = "The environment passed in."
  value       = var.environment
}

output "standard_tags" {
  description = "The five standard tags only."
  value       = local.standard_tags
}

output "tags" {
  description = "Standard tags merged with var.tags. Use this on every resource."
  value       = local.tags
}

output "resource_group_name" {
  description = "Resource group name for the estate."
  value       = local.resource_group_name
}

output "key_vault_name" {
  description = "Globally unique Key Vault name, at most 24 characters."
  value       = local.key_vault_name
}

output "secret_name" {
  description = "Name of the consolidated Ansible credentials secret."
  value       = local.secret_name
}

output "computer_name_prefix" {
  description = "At most 6 characters, for building 15-character Windows computer names."
  value       = local.computer_name_prefix
}
