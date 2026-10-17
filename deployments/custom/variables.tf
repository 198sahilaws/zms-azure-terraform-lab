variable "subscription_id" {
  description = "Target subscription. Null uses ARM_SUBSCRIPTION_ID or the az CLI default."
  type        = string
  default     = null
}

variable "resource_providers_to_register" {
  description = "Resource providers to register (azurerm 5.x registers none by default)."
  type        = list(string)
  default = [
    "Microsoft.Compute",
    "Microsoft.KeyVault",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
  ]
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "centralindia"
}

variable "prefix" {
  description = "Naming prefix."
  type        = string
  default     = "zms"
}

variable "environment" {
  description = "Estate name: Environment tag and env_<value> Ansible group."
  type        = string
  default     = "dev"
}

variable "owner" {
  description = "Owner tag."
  type        = string
  default     = ""
}

variable "cost_center" {
  description = "CostCenter tag."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Extra tags."
  type        = map(string)
  default     = {}
}

variable "vnet_cidr" {
  description = "VNet address space (same as the AWS deployment)."
  type        = string
  default     = "10.0.0.0/16"
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to reach the bastions. No default."
  type        = list(string)

  validation {
    condition     = length(var.bastion_allowed_cidrs) > 0
    error_message = "bastion_allowed_cidrs must contain at least one CIDR."
  }
}

variable "vm_size" {
  description = "Default VM size. Must support encryption at host and Trusted Launch."
  type        = string
  default     = "Standard_B2s_v2"
}

variable "control_repo_url" {
  description = "Ansible repo URL for the control node (the ZMS Azure Ansible repo by default). Set to \"\" for no automation."
  type        = string
  default     = "https://github.com/198sahilaws/zms-azure-ansible-lab.git"
}

variable "control_repo_branch" {
  description = "Branch the control node tracks."
  type        = string
  default     = "main"
}

variable "alert_webhook_url" {
  description = "Failure-alert webhook (ANSIBLE_ALERT_WEBHOOK_URL). Empty = off."
  type        = string
  default     = ""
  sensitive   = true
}

variable "windows_admin_username" {
  description = "Windows local administrator (winrm_username)."
  type        = string
  default     = "zmsadmin"
}

variable "windows_admin_password" {
  description = "Windows local administrator password (winrm_password). Required, as on AWS. Put it in secrets.auto.tfvars."
  type        = string
  sensitive   = true
}

variable "dsrm_password" {
  description = "AD DSRM password."
  type        = string
  default     = ""
  sensitive   = true
}

variable "domain_join_password" {
  description = "Domain-join password."
  type        = string
  default     = ""
  sensitive   = true
}

variable "mysql_root_password" {
  description = "MySQL/MariaDB root password."
  type        = string
  default     = ""
  sensitive   = true
}

variable "servicedesk_db_password" {
  description = "Service Desk sdapp password."
  type        = string
  default     = ""
  sensitive   = true
}

variable "samba_password" {
  description = "Samba password."
  type        = string
  default     = ""
  sensitive   = true
}

variable "zms_app_db_password" {
  description = "ZMS zmsapp password."
  type        = string
  default     = ""
  sensitive   = true
}

variable "domain_join_username" {
  description = "Domain-join account."
  type        = string
  default     = ""
}

# --- custom exposes every estate input --------------------------------------

variable "linux_hosts" {
  description = "Linux workloads (modules/compute-linux). AWS custom had 2 Amazon Linux + 2 Ubuntu; Amazon Linux is removed (decision 1)."
  type = map(object({
    distro     = string
    os_version = optional(string)
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    tags       = optional(map(string), {})
  }))
  default = {
    web = { distro = "ubuntu", role = "web" }
    db  = { distro = "ubuntu", role = "db" }
  }
}

variable "windows_hosts" {
  description = "Windows workloads (modules/compute-windows). Exactly one dc when non-empty."
  type = map(object({
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    tags       = optional(map(string), {})
  }))
  default = {
    dc     = { role = "dc" }
    client = { role = "client" }
  }
}

variable "create_linux_bastion" {
  description = "Build the Linux SSH bastion."
  type        = bool
  default     = true
}

variable "create_windows_bastion" {
  description = "Build the Windows RDP bastion."
  type        = bool
  default     = false
}

variable "enable_ansible_control" {
  description = "Build the Ansible control node."
  type        = bool
  default     = true
}

variable "private_dns_zone_name" {
  description = "Azure Private DNS zone. Empty = none. Must not equal the AD forest name while a dc exists."
  type        = string
  default     = "internal.example.local"
}

variable "dns_host_aliases" {
  description = "A record per host key next to the auto-registered names."
  type        = bool
  default     = true
}

variable "dns_servers" {
  description = "Custom VNet DNS servers. Empty = Azure DNS."
  type        = list(string)
  default     = []
}

variable "subnet_newbits" {
  description = "Bits added to the VNet prefix per tier subnet."
  type        = number
  default     = 8
}

variable "create_private_eks_subnet" {
  description = "Create the reserved private-eks tier."
  type        = bool
  default     = true
}

variable "nat_gateway_sku" {
  description = "Standard or StandardV2."
  type        = string
  default     = "Standard"
}

variable "os_disk_storage_account_type" {
  description = "OS disk type for every VM."
  type        = string
  default     = "StandardSSD_LRS"
}

variable "encryption_at_host_enabled" {
  description = "Encryption at host on every VM."
  type        = bool
  default     = true
}

variable "trusted_launch" {
  description = "Secure Boot and vTPM on every VM."
  type        = bool
  default     = true
}

variable "windows_patch_mode" {
  description = "Manual or AutomaticByOS for Windows workloads."
  type        = string
  default     = "Manual"
}

variable "populate_ansible_secret" {
  description = "Write the credentials secret."
  type        = bool
  default     = true
}

variable "write_connection_details" {
  description = "Write connection-details.txt."
  type        = bool
  default     = true
}
