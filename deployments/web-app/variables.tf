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
  default     = "webapp"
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
  description = "VNet address space. Subnets are cut from it as /24s (8 bits for a /16) at offsets 0, 10, 20, 30 (the tiers), 40 (client), 50 (infra) and 60 (ansible-management)."
  type        = string
  default     = "10.191.0.0/16"

  validation {
    condition     = can(cidrhost(var.vnet_cidr, 0)) && tonumber(split("/", var.vnet_cidr)[1]) <= 22
    error_message = "vnet_cidr must be a valid IPv4 CIDR no smaller than /22."
  }
}

variable "client_subnet_cidr" {
  description = "CIDR of the client subnet (the client VM). Null (default) cuts it from vnet_cidr at offset 40: 10.191.40.0/24 with the default VNet."
  type        = string
  default     = null

  validation {
    condition     = var.client_subnet_cidr == null || can(cidrhost(var.client_subnet_cidr, 0))
    error_message = "client_subnet_cidr must be an IPv4 CIDR block (plan also checks that it lies inside vnet_cidr and overlaps no other subnet)."
  }
}

variable "infra_subnet_cidr" {
  description = "CIDR of the infra subnet (infrastructure services; nothing is placed in it yet). Null (default) cuts it from vnet_cidr at offset 50: 10.191.50.0/24 with the default VNet."
  type        = string
  default     = null

  validation {
    condition     = var.infra_subnet_cidr == null || can(cidrhost(var.infra_subnet_cidr, 0))
    error_message = "infra_subnet_cidr must be an IPv4 CIDR block (plan also checks that it lies inside vnet_cidr and overlaps no other subnet)."
  }
}

variable "ansible_management_subnet_cidr" {
  description = "CIDR of the ansible-management subnet (the Ansible control node only). Null (default) cuts it from vnet_cidr at offset 60: 10.191.60.0/24 with the default VNet."
  type        = string
  default     = null

  validation {
    condition     = var.ansible_management_subnet_cidr == null || can(cidrhost(var.ansible_management_subnet_cidr, 0))
    error_message = "ansible_management_subnet_cidr must be an IPv4 CIDR block (plan also checks that it lies inside vnet_cidr and overlaps no other subnet)."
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
  default     = "linux"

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
  description = "Per-instance VM sizes. Keys: web, middleware, db, client, ansible_control, bastion, windows_bastion. Unlisted instances use vm_size. Resizing restarts the VM in place."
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

variable "domain_join_username" {
  description = "Domain-join account."
  type        = string
  default     = ""
}

variable "private_dns_zone_name" {
  description = "Azure Private DNS zone. AWS default webapp.internal.local; the committed AWS tfvars used alcor.co.in, which is safe here because this estate has no domain controller."
  type        = string
  default     = "webapp.internal.local"
}
