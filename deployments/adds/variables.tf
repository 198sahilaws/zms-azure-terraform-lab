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

variable "name_prefix" {
  description = "Short prefix at the front of every resource name (e.g. zms-webapp-web-ab12c). 2-10 lowercase letters or digits, starting with a letter. Changing it renames, and so replaces, everything."
  type        = string
  default     = "zms"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,9}$", var.name_prefix))
    error_message = "name_prefix must be 2-10 lowercase letters or digits and start with a letter."
  }
}

variable "environment" {
  description = "Estate name: Environment tag and env_<value> Ansible group."
  type        = string
  default     = "adds"
}

variable "project" {
  description = "Project tag."
  type        = string
  default     = "zms-azure-lab"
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
  description = "VNet address space. Tier subnets are cut from it with subnet_newbits (8: /16 -> /24) at offsets 0, 10, 20, 30."
  type        = string
  default     = "10.192.0.0/16"

  validation {
    condition     = can(cidrhost(var.vnet_cidr, 0)) && tonumber(split("/", var.vnet_cidr)[1]) <= 22
    error_message = "vnet_cidr must be a valid IPv4 CIDR no smaller than /22."
  }
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to reach the bastions. No default."
  type        = list(string)

  validation {
    condition     = length(var.bastion_allowed_cidrs) > 0
    error_message = "bastion_allowed_cidrs must contain at least one CIDR."
  }
}

variable "bastion_type" {
  description = "Which bastion to build in the public subnet: linux (SSH), windows (RDP), both, or none (reach VMs with serial console and Run Command only)."
  type        = string
  default     = "windows"

  validation {
    condition     = contains(["linux", "windows", "both", "none"], var.bastion_type)
    error_message = "bastion_type must be linux, windows, both or none."
  }
}

variable "vm_size" {
  description = "Default VM size for every instance vm_sizes does not set. Must support encryption at host and Trusted Launch in the region."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "vm_sizes" {
  description = "Per-instance VM sizes. Keys: dc, adc, rodc, client, share, ansible_control, bastion, windows_bastion. Unlisted instances use vm_size. Resizing restarts the VM in place."
  type        = map(string)
  default     = {}
}

variable "availability_zones" {
  description = "Zones to spread VMs over, e.g. [\"1\", \"2\", \"3\"]. Empty = no zone pinning (the default). Each instance's zone is picked by a hash of its name, so adding an instance never moves another. Changing a VM's zone REPLACES it."
  type        = list(string)
  default     = []
}

variable "vm_zones" {
  description = "Per-instance zone override, same keys as vm_sizes. Value \"1\", \"2\", \"3\", or \"\" for no zone."
  type        = map(string)
  default     = {}
}

variable "encryption_at_host_enabled" {
  description = "Encryption at host on every VM (decision 2). Needs the EncryptionAtHost feature registered on the subscription (README, Prerequisites); set false only where it cannot be. Changing it after apply restarts every VM."
  type        = bool
  default     = true
}

variable "trusted_launch" {
  description = "Trusted Launch (Secure Boot and vTPM) on every VM. All images in this repo are Gen2 and support it. Changing it after apply REPLACES every VM."
  type        = bool
  default     = true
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

variable "reconverge_minutes" {
  description = "How often the control node converges the estate (15-1440). The repo refresh runs at half of it. Changing it rebuilds the control node."
  type        = number
  default     = 60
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
  description = "AD DSRM (Directory Services Restore Mode) password for every domain controller (dc, adc, rodc). Required: this deployment always builds a forest, and the Ansible windows-adds, -adc and -rodc plays stop without it. Put it in secrets.auto.tfvars."
  type        = string
  default     = ""
  sensitive   = true

  # The DCs enforce the default domain password policy on it.
  validation {
    condition = (
      length(var.dsrm_password) >= 8 &&
      length([for re in ["[a-z]", "[A-Z]", "[0-9]", "[\\W_]"] : re if can(regex(re, var.dsrm_password))]) >= 3
    )
    error_message = "dsrm_password is required (this deployment always builds a forest): at least 8 characters with 3 of lowercase, uppercase, digit, symbol (the Windows domain password policy). Set it in secrets.auto.tfvars."
  }
}

variable "domain_join_password" {
  description = "Password for domain_join_username. Leave empty together with domain_join_username to use the Windows admin account and its password."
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

variable "ad_domain_name" {
  description = "DNS name of the AD forest the domain controllers build, e.g. corp.example.com. Default safemarch.local. Changing it after the forest exists does NOT rename the domain (Ansible only builds a forest once); rebuild the Windows VMs instead."
  type        = string
  default     = "safemarch.local"

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$", var.ad_domain_name)) && length(var.ad_domain_name) <= 64
    error_message = "ad_domain_name must be a lowercase DNS name with at least two labels and at most 64 characters, e.g. corp.example.com (a single-label name such as \"corp\" is not supported by AD DS)."
  }
}

variable "ad_netbios_name" {
  description = "NetBIOS name of the domain. Empty (default) uses the first label of ad_domain_name in upper case, cut to 15 characters (safemarch.local -> SAFEMARCH)."
  type        = string
  default     = ""

  validation {
    condition     = var.ad_netbios_name == "" || can(regex("^[A-Z0-9][A-Z0-9-]{0,14}$", var.ad_netbios_name))
    error_message = "ad_netbios_name must be 1-15 uppercase letters, digits or hyphens."
  }
}

variable "domain_join_username" {
  description = "Domain-join account (domain_join_username). Leave empty to use the Windows admin account (windows_admin_username), which the forest root DC carries into the domain and Ansible makes a Domain Admin. If you name that same account here, domain_join_password must equal windows_admin_password (terraform plan warns otherwise)."
  type        = string
  default     = ""
}
