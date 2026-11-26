variable "base_name" {
  description = "naming.base_name."
  type        = string
}

variable "suffix" {
  description = "naming.suffix."
  type        = string
}

variable "computer_name_prefix" {
  description = "naming.computer_name_prefix. The computer name is \"<prefix>-bastion\", at most 14 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{0,5}$", var.computer_name_prefix))
    error_message = "computer_name_prefix must be 1-6 lowercase letters or digits, starting with a letter."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group."
  type        = string
}

variable "tags" {
  description = "naming.tags."
  type        = map(string)
  default     = {}
}

variable "subnet_id" {
  description = "network.public_subnet_id."
  type        = string
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed on tcp/3389. No default, as on AWS."
  type        = list(string)

  validation {
    condition     = length(var.bastion_allowed_cidrs) > 0 && alltrue([for c in var.bastion_allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "bastion_allowed_cidrs must contain at least one CIDR block."
  }
}

variable "create_public_ip" {
  description = "Attach a Standard static public IP."
  type        = bool
  default     = true
}

variable "admin_username" {
  description = "Local administrator. Same account and validation rules as compute-windows."
  type        = string
  default     = "zmsadmin"
}

variable "admin_password" {
  description = "Local administrator password. Changing it replaces the VM."
  type        = string
  sensitive   = true
}

variable "size" {
  description = "VM size."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "image" {
  description = "Windows Server 2022 Gen2 (supports Trusted Launch), as on AWS. 2022-datacenter-g2 confirmed in centralindia on 2026-10-16; 2025-datacenter-g2 is also available there."
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = optional(string, "latest")
  })
  default = { publisher = "MicrosoftWindowsServer", offer = "WindowsServer", sku = "2022-datacenter-g2" }
}

variable "os_disk_storage_account_type" {
  description = "OS disk type."
  type        = string
  default     = "StandardSSD_LRS"
}

variable "encryption_at_host_enabled" {
  description = "Encryption at host (decision 2)."
  type        = bool
  default     = true
}

variable "trusted_launch" {
  description = "Secure Boot and vTPM."
  type        = bool
  default     = true
}

variable "patch_mode" {
  description = "Manual or AutomaticByOS. The bastion is not managed by Ansible, so automatic updates are a reasonable choice here."
  type        = string
  default     = "AutomaticByOS"

  validation {
    condition     = contains(["Manual", "AutomaticByOS"], var.patch_mode)
    error_message = "patch_mode must be Manual or AutomaticByOS."
  }
}

variable "zone" {
  description = "Availability zone (\"1\", \"2\" or \"3\"). Null places the VM with no zone pinning. Changing it replaces the VM."
  type        = string
  default     = null

  validation {
    condition     = var.zone == null || contains(["1", "2", "3"], coalesce(var.zone, "x"))
    error_message = "zone must be \"1\", \"2\", \"3\" or null."
  }
}

variable "bootstrap_winrm" {
  description = "Enable WinRM over HTTPS (5986) on the Windows bastion with the workloads' winrm-bootstrap.ps1, so the Ansible control node can run the flow tests' F5/F6 probes from it. false keeps the bastion fully unmanaged."
  type        = bool
  default     = true
}
