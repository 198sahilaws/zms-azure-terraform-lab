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
  default     = "ringfence"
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
  default     = "10.90.0.0/16"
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

variable "environments" {
  description = "Ring names (AppEnv), 2-3 entries of 2-12 lowercase letters/digits. Append-only: list position sets each ring's /20 (prod 10.90.16.0/20, uat .32.0/20, dev .48.0/20 with the defaults)."
  type        = list(string)
  default     = ["prod", "uat", "dev"]
}

variable "tier_os" {
  description = "Distro per tier, in every ring. Ubuntu by default, as on AWS (where rings could only be Ubuntu)."
  type = map(object({
    distro     = string
    os_version = optional(string)
  }))
  default = {
    web        = { distro = "ubuntu" }
    middleware = { distro = "ubuntu" }
    db         = { distro = "ubuntu" }
    client     = { distro = "ubuntu" }
  }
}

variable "blocked_egress_rings" {
  description = "Rings whose internet egress is cut (0.0.0.0/0 -> None on the ring route table)."
  type        = set(string)
  default     = []
}

variable "private_dns_zone_name" {
  description = "Azure Private DNS zone. AWS default ringfence.internal.local; the committed AWS tfvars used alcor.co.in, which is safe here (no domain controller)."
  type        = string
  default     = "ringfence.internal.local"
}
