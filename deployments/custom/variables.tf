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
  default     = "dev"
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
  default     = "10.0.0.0/16"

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
  description = "Per-instance VM sizes. Keys: any linux_hosts or windows_hosts key, ansible_control, bastion, windows_bastion. Unlisted instances use vm_size. Resizing restarts the VM in place."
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
  description = "AD DSRM (Directory Services Restore Mode) password for every domain controller. Required when windows_hosts has a dc, adc or rodc: the Ansible windows-adds, -adc and -rodc plays stop without it. Put it in secrets.auto.tfvars."
  type        = string
  default     = ""
  sensitive   = true

  # Cross-variable validation needs Terraform 1.9+ (versions.tf requires it).
  validation {
    condition = (
      length([for h in values(var.windows_hosts) : h if contains(["dc", "adc", "rodc"], h.role)]) == 0 || (
        length(var.dsrm_password) >= 8 &&
        length([for re in ["[a-z]", "[A-Z]", "[0-9]", "[\\W_]"] : re if can(regex(re, var.dsrm_password))]) >= 3
      )
    )
    error_message = "windows_hosts has a domain controller, so dsrm_password is required: at least 8 characters with 3 of lowercase, uppercase, digit, symbol (the Windows domain password policy). Set it in secrets.auto.tfvars."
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
  description = "Domain-join account (domain_join_username). Leave empty to use the Windows admin account (windows_admin_username), which the forest root DC carries into the domain and Ansible makes a Domain Admin. If you name that same account here, domain_join_password must equal windows_admin_password (terraform plan warns otherwise)."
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
