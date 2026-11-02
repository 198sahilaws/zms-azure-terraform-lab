# ---------------------------------------------------------------------------
# Identity of the estate
# ---------------------------------------------------------------------------

variable "location" {
  description = "Azure region."
  type        = string
}

variable "prefix" {
  description = "naming prefix (2-10 lowercase letters/digits)."
  type        = string
  default     = "zms"
}

variable "environment" {
  description = "Estate name; becomes the Environment tag and the env_<value> Ansible group."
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
  description = "Extra tags for every resource."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

variable "vnet_cidr" {
  description = "VNet address space."
  type        = string
}

variable "subnet_newbits" {
  description = "Bits added to the VNet prefix per tier subnet (8: /16 -> /24, as on AWS)."
  type        = number
  default     = 8
}

variable "extra_subnets" {
  description = "Subnets beyond the four tiers, keyed by name: { identity = { offset = 40 } } (see modules/network). Each gets the flat NSG and the NAT Gateway."
  type = map(object({
    offset = optional(number)
    cidr   = optional(string)
  }))
  default = {}
}

variable "windows_subnet" {
  description = "Subnet for every Windows workload (windows_hosts): a tier name or an extra_subnets name. dc, adc and rodc take their static IPs (.10, .11, .12) from it."
  type        = string
  default     = "private-app"

  validation {
    condition     = contains(concat(["public", "private-app", "management"], var.create_private_eks_subnet ? ["private-eks"] : [], keys(var.extra_subnets)), var.windows_subnet)
    error_message = "windows_subnet must be public, private-app, management, private-eks (when create_private_eks_subnet) or a key of extra_subnets."
  }
}

variable "control_subnet" {
  description = "Subnet for the Ansible control node: a tier name or an extra_subnets name (web-app and web-app-adds use their \"ansible-management\" subnet). Moving it changes the node's private IP; nothing addresses the node by IP, so Ansible keeps working."
  type        = string
  default     = "management"

  validation {
    condition     = contains(concat(["public", "private-app", "management"], var.create_private_eks_subnet ? ["private-eks"] : [], keys(var.extra_subnets)), var.control_subnet)
    error_message = "control_subnet must be public, private-app, management, private-eks (when create_private_eks_subnet) or a key of extra_subnets."
  }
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

variable "dns_servers" {
  description = "Custom VNet DNS servers. Empty uses Azure DNS."
  type        = list(string)
  default     = []
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to reach the bastions. No default."
  type        = list(string)
}

variable "private_dns_zone_name" {
  description = "Azure Private DNS zone for the estate. Empty creates none (use empty for adds, where the domain controllers own DNS)."
  type        = string
  default     = ""
}

variable "dns_host_aliases" {
  description = "Add an A record per host key (e.g. web.<zone>) next to the auto-registered computer names."
  type        = bool
  default     = true
}

variable "ad_domain_name" {
  description = "The AD forest name the Ansible windows-adds play builds. Used to warn if the Private DNS zone has the same name while a dc is present, and, with publish_ad_domain, tagged on every Windows host for Ansible to read."
  type        = string
  default     = "alcor.co.in"
}

variable "publish_ad_domain" {
  description = "Tag every Windows host with ADDomain = ad_domain_name and ADNetBIOS = ad_netbios_name, so the Ansible AD plays build and join that forest instead of their built-in alcor.co.in. Off by default: custom keeps alcor.co.in and its tags unchanged; adds and web-app-adds turn it on."
  type        = bool
  default     = false
}

variable "ad_netbios_name" {
  description = "NetBIOS name published with publish_ad_domain. Empty derives it in Ansible from the first label of ad_domain_name (upper case, at most 15 characters)."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Compute
# ---------------------------------------------------------------------------

variable "vm_size" {
  description = "Default size for every VM that vm_sizes (and a host's own size) does not set. Must support encryption at host and Trusted Launch."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "vm_sizes" {
  description = <<-EOT
    Per-instance VM sizes, keyed by instance name: a linux_hosts or
    windows_hosts key, or ansible_control, bastion, windows_bastion. Anything
    not listed uses vm_size. A size set on the host itself (linux_hosts[k].size)
    wins over this map. Resizing is an in-place update (the VM restarts).
  EOT
  type        = map(string)
  default     = {}
}

variable "availability_zones" {
  description = <<-EOT
    Zones to spread VMs over, e.g. ["1", "2", "3"]. Empty (default) pins no
    VM to a zone. Each instance's zone is picked from this list by a hash of
    its name, so adding or removing an instance never moves another one.
    vm_zones overrides the pick per instance. Changing a VM's zone REPLACES it.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for z in var.availability_zones : contains(["1", "2", "3"], z)])
    error_message = "availability_zones entries must be \"1\", \"2\" or \"3\"."
  }
}

variable "vm_zones" {
  description = "Per-instance zone override, keyed like vm_sizes. \"\" means no zone for that instance. A zone set on the host itself (linux_hosts[k].zone) wins."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for z in values(var.vm_zones) : contains(["", "1", "2", "3"], z)])
    error_message = "vm_zones values must be \"1\", \"2\", \"3\" or \"\" (no zone)."
  }
}

variable "os_disk_storage_account_type" {
  description = "OS disk type for every VM."
  type        = string
  default     = "StandardSSD_LRS"
}

variable "encryption_at_host_enabled" {
  description = "Encryption at host on every VM (decision 2)."
  type        = bool
  default     = true
}

variable "trusted_launch" {
  description = "Secure Boot and vTPM on every VM."
  type        = bool
  default     = true
}

variable "linux_hosts" {
  description = "Linux workloads (see modules/compute-linux). Keys must not collide with windows_hosts keys. subnet names the subnet a host goes in (a tier or an extra_subnets name); omitted means private-app."
  type = map(object({
    distro     = string
    os_version = optional(string)
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    subnet     = optional(string)
    tags       = optional(map(string), {})
  }))
  default = {}

  validation {
    condition = alltrue([for h in values(var.linux_hosts) : h.subnet == null || contains(
      concat(["public", "private-app", "management"], var.create_private_eks_subnet ? ["private-eks"] : [], keys(var.extra_subnets)), coalesce(h.subnet, "-")
    )])
    error_message = "linux_hosts subnet must be public, private-app, management, private-eks (when create_private_eks_subnet) or a key of extra_subnets."
  }
}

variable "windows_hosts" {
  description = "Windows workloads (see modules/compute-windows). Keys at most 8 characters and distinct from linux_hosts keys."
  type = map(object({
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    tags       = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = length(setintersection(keys(var.windows_hosts), keys(var.linux_hosts))) == 0
    error_message = "windows_hosts and linux_hosts must not share keys (they become DNS aliases and VM names)."
  }
}

variable "windows_patch_mode" {
  description = "Manual (Windows Update off) or AutomaticByOS, for Windows workloads."
  type        = string
  default     = "Manual"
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

# ---------------------------------------------------------------------------
# Ansible control node
# ---------------------------------------------------------------------------

variable "enable_ansible_control" {
  description = "Build the Ansible control node (and its identity and Key Vault grants)."
  type        = bool
  default     = true
}

variable "control_repo_url" {
  description = "Ansible repo URL. Empty = no automation (supported)."
  type        = string
  default     = ""
}

variable "control_repo_branch" {
  description = "Branch the control node tracks."
  type        = string
  default     = "main"
}

variable "reconverge_minutes" {
  description = "Estate converge interval on the control node; the repo refresh runs at half of it (see modules/ansible-control). Changing it rebuilds the control node."
  type        = number
  default     = 60
}

# ---------------------------------------------------------------------------
# Credentials: the 10-key Ansible secret
# ---------------------------------------------------------------------------

variable "populate_ansible_secret" {
  description = "Write the credentials secret."
  type        = bool
  default     = true
}

variable "windows_admin_username" {
  description = "Windows local administrator (winrm_username)."
  type        = string
  default     = "zmsadmin"
}

variable "windows_admin_password" {
  description = "Windows local administrator password (winrm_password). Required, as on AWS."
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
  description = "Domain-join account (domain_join_username). Leave empty to use the Windows admin account (windows_admin_username), which the forest root DC carries into the domain and Ansible makes a Domain Admin. If you name that same account here, domain_join_password must equal windows_admin_password (terraform plan warns otherwise)."
  type        = string
  default     = ""
}

variable "domain_join_password" {
  description = "Password for domain_join_username. Leave empty together with domain_join_username to use the Windows admin account and its password."
  type        = string
  sensitive   = true
  default     = ""
}

variable "mysql_root_password" {
  description = "MySQL/MariaDB root password."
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
  description = "ZMS zmsapp password (new tenth key)."
  type        = string
  sensitive   = true
  default     = ""
}

# ---------------------------------------------------------------------------
# Operator output
# ---------------------------------------------------------------------------

variable "write_connection_details" {
  description = "Write connection-details.txt (no secrets) into the deployment directory."
  type        = bool
  default     = true
}
