# ---------------------------------------------------------------------------
# Vault
# ---------------------------------------------------------------------------

variable "key_vault_name" {
  description = "naming.key_vault_name. Globally unique, at most 24 characters."
  type        = string
}

variable "secret_name" {
  description = "naming.secret_name. Letters, digits and hyphens only."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,127}$", var.secret_name))
    error_message = "Key Vault secret names allow only letters, digits and hyphens, 1-127 characters."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the vault."
  type        = string
}

variable "tags" {
  description = "naming.tags."
  type        = map(string)
  default     = {}
}

variable "soft_delete_retention_days" {
  description = "Soft-delete retention, 7-90 days. Can only be set when the vault is created. Kept at the minimum because this lab is torn down and rebuilt."
  type        = number
  default     = 7

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

# ---------------------------------------------------------------------------
# Access
# ---------------------------------------------------------------------------

variable "grant_deployer_access" {
  description = "Grant whoever runs Terraform Key Vault Secrets Officer on the vault. Needed to write the secret, because the vault uses RBAC and ownership of the subscription grants no data-plane access."
  type        = bool
  default     = true
}

variable "rbac_propagation_wait" {
  description = "Pause between the deployer role assignment and the first secret write. Azure RBAC can take a minute or more to propagate; too short shows up as a 403 on the first apply only."
  type        = string
  default     = "60s"
}

variable "attach_secrets_policy" {
  description = "Grant reader_principal_id Key Vault Secrets User on the vault. A flag rather than a check on the ID, because the ID comes from another module and is unknown at plan time, so it cannot drive count. Same reasoning as the AWS flag of the same name."
  type        = bool
  default     = false
}

variable "reader_principal_id" {
  description = "Principal (object) ID of the control node identity. Required when attach_secrets_policy is true."
  type        = string
  default     = ""
  nullable    = false
}

# ---------------------------------------------------------------------------
# Secret content: the consolidated Ansible credentials document (10 keys)
# ---------------------------------------------------------------------------

variable "populate_ansible_secret" {
  description = "Write the secret. With false the vault exists but the secret does not, and every Ansible lookup fails rather than returning empty (same behaviour as the AWS build)."
  type        = bool
  default     = true
}

variable "ssh_private_key" {
  description = "keypair.private_key_pem."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}

variable "winrm_username" {
  description = "Windows local administrator, used by Ansible over WinRM. Must equal admin_username on the Windows VMs."
  type        = string
  default     = "zmsadmin"
  nullable    = false
}

variable "winrm_password" {
  description = "Windows local administrator password. Required, no default, as in the AWS build."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.winrm_password) > 0
    error_message = "winrm_password must not be empty."
  }
}

variable "dsrm_password" {
  description = "AD Directory Services Restore Mode password (windows-adds, -adc, -rodc)."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}

variable "domain_join_username" {
  description = "Account used to join the domain and promote ADC/RODC. Empty: Ansible uses winrm_username / winrm_password instead (the Windows admin account, a Domain Admin once the forest exists)."
  type        = string
  default     = ""
  nullable    = false
}

variable "domain_join_password" {
  description = "Password for domain_join_username."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}

variable "mysql_root_password" {
  description = "MySQL/MariaDB root password on the database hosts."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}

variable "servicedesk_db_password" {
  description = "Service Desk sdapp account password. Ansible falls back to mysql_root_password when empty."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}

variable "samba_password" {
  description = "Samba share password (linux-fileshare)."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}

variable "zms_app_db_password" {
  description = "ZMS microservices zmsapp account password. New tenth key: on AWS this silently fell back to mysql_root_password. The Ansible roles must be updated to read it."
  type        = string
  sensitive   = true
  default     = ""
  nullable    = false
}
