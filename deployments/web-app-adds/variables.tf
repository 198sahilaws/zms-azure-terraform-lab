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
  default     = "webappad"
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
  description = "VNet address space. Tier subnets are cut from it with subnet_newbits (8: /16 -> /24) at offsets 0, 10, 20, 30 (the tiers), 40 (client), 50 (infra) and 60 (ansible-management), unless client_subnet_cidr / infra_subnet_cidr / ansible_management_subnet_cidr are set."
  type        = string
  default     = "10.193.0.0/16"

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
  description = "Per-instance VM sizes. Keys: web, middleware, db, client, dc, rodc, ansible_control, bastion, windows_bastion. Unlisted instances use vm_size. Resizing restarts the VM in place."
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
  description = "AD DSRM (Directory Services Restore Mode) password for both domain controllers. Required here, because this deployment always builds a forest: the Ansible windows-adds and windows-rodc plays stop without it. Put it in secrets.auto.tfvars."
  type        = string
  sensitive   = true

  # The DCs enforce the default domain password policy on it.
  validation {
    condition = (
      length(var.dsrm_password) >= 8 &&
      length([for re in ["[a-z]", "[A-Z]", "[0-9]", "[\\W_]"] : re if can(regex(re, var.dsrm_password))]) >= 3
    )
    error_message = "dsrm_password must be at least 8 characters with 3 of: lowercase, uppercase, digit, symbol (the Windows domain password policy)."
  }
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
  description = "Azure Private DNS zone for the Linux tiers (auto-registration plus web/middleware/db/client aliases). \"\" creates none. Must differ from ad_domain_name: a private zone named like the forest would answer for it instead of the domain controllers."
  type        = string
  default     = "webappad.internal.local"

  validation {
    condition     = lower(var.private_dns_zone_name) != lower(var.ad_domain_name)
    error_message = "private_dns_zone_name must not equal ad_domain_name. The domain controllers are authoritative for the forest; use a different zone name, or \"\" for none."
  }
}

# ---------------------------------------------------------------------------
# Linux distribution for the Service Desk tiers
# ---------------------------------------------------------------------------

variable "linux_distro" {
  description = "Distribution for every Linux tier (web, middleware, db, client): ubuntu, rhel or sles. tier_os overrides it per tier. Changing it REPLACES the VMs it affects."
  type        = string
  default     = "ubuntu"

  validation {
    condition     = contains(["ubuntu", "rhel", "sles"], var.linux_distro)
    error_message = "linux_distro must be ubuntu, rhel or sles."
  }
}

variable "linux_os_version" {
  description = "Version of linux_distro: ubuntu 22.04 | 24.04 | 26.04, rhel 8 | 9 | 10, sles 15 | 16. Null (default) picks ubuntu 24.04, rhel 9 or sles 15 (SP7). Changing it REPLACES the VMs it affects."
  type        = string
  default     = null

  # Cross-variable validation needs Terraform 1.9+ (versions.tf).
  validation {
    condition = var.linux_os_version == null || contains(
      lookup({ ubuntu = ["22.04", "24.04", "26.04"], rhel = ["8", "9", "10"], sles = ["15", "16"] }, var.linux_distro, []),
      coalesce(var.linux_os_version, "-")
    )
    error_message = "linux_os_version does not match linux_distro: ubuntu takes 22.04, 24.04 or 26.04, rhel 8, 9 or 10, sles 15 or 16 (or leave it null for the default)."
  }
}

variable "tier_os" {
  description = <<-EOT
    Per-tier override of linux_distro / linux_os_version. Keys: web,
    middleware, db, client; tiers not listed use linux_distro. os_version null
    picks that distro's default (ubuntu 24.04, rhel 9, sles 15). Example:
      tier_os = { db = { distro = "rhel", os_version = "9" } }
  EOT
  type = map(object({
    distro     = string
    os_version = optional(string)
  }))
  default = {}

  validation {
    condition     = length(setsubtract(keys(var.tier_os), ["web", "middleware", "db", "client"])) == 0
    error_message = "tier_os keys must be web, middleware, db or client."
  }

  validation {
    condition = alltrue([for o in values(var.tier_os) : (
      contains(["ubuntu", "rhel", "sles"], o.distro) &&
      (o.os_version == null || contains(
        lookup({ ubuntu = ["22.04", "24.04", "26.04"], rhel = ["8", "9", "10"], sles = ["15", "16"] }, o.distro, []),
        coalesce(o.os_version, "-")
      ))
    )])
    error_message = "Each tier_os entry needs distro ubuntu, rhel or sles, and an os_version that distro offers: ubuntu 22.04 | 24.04 | 26.04, rhel 8 | 9 | 10, sles 15 | 16 (or none)."
  }
}

# ---------------------------------------------------------------------------
# Active Directory
# ---------------------------------------------------------------------------

variable "ad_domain_name" {
  description = "DNS name of the AD forest the domain controllers build, e.g. corp.example.com. No default: Terraform asks for it at plan time unless it is set in terraform.tfvars. Changing it after the forest exists does NOT rename the domain (Ansible only builds a forest once); rebuild the DCs instead."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$", var.ad_domain_name)) && length(var.ad_domain_name) <= 64
    error_message = "ad_domain_name must be a lowercase DNS name with at least two labels and at most 64 characters, e.g. corp.example.com (a single-label name such as \"corp\" is not supported by AD DS)."
  }
}

variable "ad_netbios_name" {
  description = "NetBIOS name of the domain. Empty (default) uses the first label of ad_domain_name in upper case, cut to 15 characters (corp.example.com -> CORP)."
  type        = string
  default     = ""

  validation {
    condition     = var.ad_netbios_name == "" || can(regex("^[A-Z0-9][A-Z0-9-]{0,14}$", var.ad_netbios_name))
    error_message = "ad_netbios_name must be 1-15 uppercase letters, digits or hyphens."
  }
}

variable "client_subnet_cidr" {
  description = "CIDR of the client subnet (the client VM). Null (default) cuts it from vnet_cidr at offset 40: 10.193.40.0/24 with the default VNet."
  type        = string
  default     = null

  validation {
    condition     = var.client_subnet_cidr == null || can(cidrhost(var.client_subnet_cidr, 0))
    error_message = "client_subnet_cidr must be an IPv4 CIDR block (plan also checks that it lies inside vnet_cidr and overlaps no other subnet)."
  }
}

variable "infra_subnet_cidr" {
  description = "CIDR of the infra subnet, which holds both domain controllers. Null (default) cuts it from vnet_cidr at offset 50: 10.193.50.0/24 with the default VNet. The dc takes .10 and the rodc .12 of it."
  type        = string
  default     = null

  validation {
    condition     = var.infra_subnet_cidr == null || can(cidrhost(var.infra_subnet_cidr, 12))
    error_message = "infra_subnet_cidr must be an IPv4 CIDR large enough to hold host .12 (a /28 or larger)."
  }
}

variable "ansible_management_subnet_cidr" {
  description = "CIDR of the ansible-management subnet (the Ansible control node only). Null (default) cuts it from vnet_cidr at offset 60: 10.193.60.0/24 with the default VNet."
  type        = string
  default     = null

  validation {
    condition     = var.ansible_management_subnet_cidr == null || can(cidrhost(var.ansible_management_subnet_cidr, 0))
    error_message = "ansible_management_subnet_cidr must be an IPv4 CIDR block (plan also checks that it lies inside vnet_cidr and overlaps no other subnet)."
  }
}
