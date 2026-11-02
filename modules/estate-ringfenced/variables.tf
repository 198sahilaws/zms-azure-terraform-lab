variable "location" {
  description = "Azure region."
  type        = string
}

variable "prefix" {
  description = "naming prefix."
  type        = string
  default     = "zms"
}

variable "environment" {
  description = "Estate name (Environment tag), e.g. ringfence. The rings are a separate axis: var.environments, tagged AppEnv."
  type        = string
}

variable "owner" {
  description = "Owner tag."
  type        = string
  default     = ""
}

variable "project" {
  description = "Project tag."
  type        = string
  default     = "zms-azure-lab"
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

# Network and rings

variable "vnet_cidr" {
  description = "VNet address space (AWS default 10.90.0.0/16)."
  type        = string
}

variable "environments" {
  description = "Ring names, 2-3 entries. Append-only: list position sets each ring's /20."
  type        = list(string)
}

variable "tier_os" {
  description = "Distro per tier, applied in every ring. AWS could only build Ubuntu rings; any supported distro works here. Changing a tier's distro replaces that tier's VMs in every ring."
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

  validation {
    condition     = toset(keys(var.tier_os)) == toset(["web", "middleware", "db", "client"])
    error_message = "tier_os must have exactly the keys web, middleware, db, client."
  }
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to reach the shared bastion. No default."
  type        = list(string)
}

variable "blocked_egress_rings" {
  description = "Rings whose internet egress is cut (route 0.0.0.0/0 -> None)."
  type        = set(string)
  default     = []
}

variable "nat_gateway_sku" {
  description = "Standard or StandardV2."
  type        = string
  default     = "Standard"
}

variable "dns_servers" {
  description = "Custom VNet DNS servers."
  type        = list(string)
  default     = []
}

variable "private_dns_zone_name" {
  description = "Azure Private DNS zone. Empty creates none."
  type        = string
  default     = ""
}

variable "dns_host_aliases" {
  description = "A record per host key (<ring>-<tier>.<zone>)."
  type        = bool
  default     = true
}

# Compute

variable "vm_size" {
  description = "Default VM size for every instance vm_sizes does not set."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "vm_sizes" {
  description = <<-EOT
    Per-instance VM sizes. Keys: a ring host ("prod-web"), a tier, applied in
    every ring ("web"), or ansible_control, bastion, windows_bastion. The
    ring-host key wins over the tier key; anything unlisted uses vm_size.
  EOT
  type        = map(string)
  default     = {}
}

variable "availability_zones" {
  description = "Zones to spread VMs over, e.g. [\"1\", \"2\", \"3\"]. Empty pins none. Picked per instance by a hash of its name; vm_zones overrides. Changing a VM's zone replaces it."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for z in var.availability_zones : contains(["1", "2", "3"], z)])
    error_message = "availability_zones entries must be \"1\", \"2\" or \"3\"."
  }
}

variable "vm_zones" {
  description = "Per-instance zone override, keyed like vm_sizes (ring host, tier, or infra key). \"\" means no zone."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for z in values(var.vm_zones) : contains(["", "1", "2", "3"], z)])
    error_message = "vm_zones values must be \"1\", \"2\", \"3\" or \"\" (no zone)."
  }
}

variable "os_disk_storage_account_type" {
  description = "OS disk type."
  type        = string
  default     = "StandardSSD_LRS"
}

variable "encryption_at_host_enabled" {
  description = "Encryption at host."
  type        = bool
  default     = true
}

variable "trusted_launch" {
  description = "Secure Boot and vTPM."
  type        = bool
  default     = true
}

variable "create_linux_bastion" {
  description = "Build the shared Linux bastion."
  type        = bool
  default     = true
}

variable "create_windows_bastion" {
  description = "Build a shared Windows RDP bastion in the public subnet. The shared /24s are trusted by every ring NSG, so it reaches all rings."
  type        = bool
  default     = false
}

variable "windows_bastion_patch_mode" {
  description = "Patch mode for the Windows bastion."
  type        = string
  default     = "AutomaticByOS"
}

# Ansible control node

variable "enable_ansible_control" {
  description = "Build the shared control node in the management subnet."
  type        = bool
  default     = true
}

variable "control_repo_url" {
  description = "Ansible repo URL. Empty = no automation."
  type        = string
  default     = ""
}

variable "control_repo_branch" {
  description = "Branch the control node tracks."
  type        = string
  default     = "main"
}

variable "reconverge_minutes" {
  description = "Estate converge interval on the control node; the repo refresh runs at half of it. Changing it rebuilds the control node."
  type        = number
  default     = 60
}

# Credentials (the 10-key secret)

variable "populate_ansible_secret" {
  description = "Write the credentials secret."
  type        = bool
  default     = true
}

variable "windows_admin_username" {
  description = "winrm_username (no Windows hosts here, but the secret key is part of the contract)."
  type        = string
  default     = "zmsadmin"
}

variable "windows_admin_password" {
  description = "winrm_password. Required, as on AWS."
  type        = string
  sensitive   = true
}

variable "dsrm_password" {
  description = "AD DSRM password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "domain_join_username" {
  description = "Domain-join account."
  type        = string
  default     = ""
}

variable "domain_join_password" {
  description = "Domain-join password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "mysql_root_password" {
  description = "MySQL root password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "servicedesk_db_password" {
  description = "Service Desk sdapp password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "samba_password" {
  description = "Samba password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "zms_app_db_password" {
  description = "ZMS zmsapp password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "write_connection_details" {
  description = "Write connection-details.txt and verify-ring-fence.sh into the deployment directory."
  type        = bool
  default     = true
}
