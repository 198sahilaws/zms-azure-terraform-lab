variable "base_name" {
  description = "naming.base_name."
  type        = string
}

variable "suffix" {
  description = "naming.suffix."
  type        = string
}

variable "location" {
  description = "Azure region. Also written to estate.env as AZURE_LOCATION."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the control node's VM, NIC and disk."
  type        = string
}

variable "tags" {
  description = "naming.tags."
  type        = map(string)
  default     = {}
}

variable "subnet_id" {
  description = "Subnet for the control node: estate passes network.subnet_ids[var.control_subnet] (management by default, ansible-management in web-app and web-app-adds). No public IP: reach the node through the bastion or serial console."
  type        = string
}

variable "private_ip" {
  description = "Optional static private IP. Null uses dynamic allocation."
  type        = string
  default     = null
}

variable "size" {
  description = "VM size. Must support encryption at host and Trusted Launch if those are enabled."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "image" {
  description = "Ubuntu image. The bootstrap script assumes apt and the ansible PPA."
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

variable "ssh_public_key" {
  description = "keypair.public_key_openssh."
  type        = string
}

variable "identity_id" {
  description = "identity.control_identity_id: attached to the VM."
  type        = string
}

# ---------------------------------------------------------------------------
# Values written to /etc/ansible/estate.env (contract 3). Changing any of
# them changes custom_data, which replaces the VM.
# ---------------------------------------------------------------------------

variable "identity_client_id" {
  description = "identity.control_client_id -> AZURE_CLIENT_ID. Selects the user-assigned identity for azure.azcollection managed-identity auth."
  type        = string
}

variable "subscription_id" {
  description = "-> AZURE_SUBSCRIPTION_ID. Required by the azure_rm inventory plugin with managed identity."
  type        = string
}

variable "inventory_resource_group" {
  description = "-> ANSIBLE_RESOURCE_GROUP. The estate boundary for the azure_rm inventory (include_vm_resource_groups)."
  type        = string
}

variable "key_vault_name" {
  description = "secrets.key_vault_name -> ANSIBLE_KEYVAULT_NAME."
  type        = string
}

variable "secret_name" {
  description = "secrets.secret_name -> ANSIBLE_SECRET_NAME."
  type        = string
}

variable "estate" {
  description = "naming.environment -> ANSIBLE_ESTATE (the Environment tag value). On AWS this came from var.tags[\"Environment\"]; here it is passed explicitly."
  type        = string
}

variable "control_repo_url" {
  description = "Git URL of the Ansible repo. Empty is a supported no-automation state: the bootstrap exits cleanly and disables its timer."
  type        = string
  default     = ""

  validation {
    condition     = !strcontains(var.control_repo_url, "'") && !strcontains(var.control_repo_url, " ")
    error_message = "control_repo_url must not contain quotes or spaces."
  }
}

variable "control_repo_branch" {
  description = "Branch the control node tracks."
  type        = string
  default     = "main"

  validation {
    condition     = can(regex("^[A-Za-z0-9._/-]+$", var.control_repo_branch))
    error_message = "control_repo_branch may contain only letters, digits, dot, underscore, slash and hyphen."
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

variable "reconverge_minutes" {
  description = <<-EOT
    How often the control node converges the estate (ansible-estate.timer,
    OnUnitActiveSec). The repo refresh and self-converge (ansible-bootstrap.timer)
    runs at half that interval, minimum 5 minutes, keeping the AWS ratio of two
    bootstrap runs per estate run (60 -> 60/30, the Ansible repo's own defaults).
    Applied as systemd drop-ins written by cloud-init, so the unit files in the
    Ansible repo stay unchanged. On AWS this variable existed but was never
    used. It is part of custom_data: changing it rebuilds the control node.
  EOT
  type        = number
  default     = 60

  validation {
    condition     = var.reconverge_minutes == floor(var.reconverge_minutes) && var.reconverge_minutes >= 15 && var.reconverge_minutes <= 1440
    error_message = "reconverge_minutes must be a whole number from 15 to 1440."
  }
}
