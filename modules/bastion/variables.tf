variable "base_name" {
  description = "naming.base_name."
  type        = string
}

variable "suffix" {
  description = "naming.suffix."
  type        = string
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
  description = "Source CIDRs allowed on tcp/22. No default, as on AWS."
  type        = list(string)

  validation {
    condition     = length(var.bastion_allowed_cidrs) > 0 && alltrue([for c in var.bastion_allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "bastion_allowed_cidrs must contain at least one CIDR block."
  }
}

variable "create_public_ip" {
  description = "Attach a Standard static public IP (the AWS optional EIP). Without it the bastion is reachable only from inside the VNet."
  type        = bool
  default     = true
}

variable "ssh_public_key" {
  description = "keypair.public_key_openssh."
  type        = string
}

variable "admin_username" {
  description = "Login user."
  type        = string
  default     = "ubuntu"
}

variable "size" {
  description = "VM size."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "image" {
  description = "Ubuntu image."
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = optional(string, "latest")
  })
  default = { publisher = "Canonical", offer = "ubuntu-24_04-lts", sku = "server" }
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

variable "zone" {
  description = "Availability zone (\"1\", \"2\" or \"3\"). Null places the VM with no zone pinning. Changing it replaces the VM."
  type        = string
  default     = null

  validation {
    condition     = var.zone == null || contains(["1", "2", "3"], coalesce(var.zone, "x"))
    error_message = "zone must be \"1\", \"2\", \"3\" or null."
  }
}
