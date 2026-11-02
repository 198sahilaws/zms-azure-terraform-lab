variable "base_name" {
  description = "naming.base_name."
  type        = string
}

variable "suffix" {
  description = "naming.suffix."
  type        = string
}

variable "computer_name_prefix" {
  description = "naming.computer_name_prefix (at most 6 characters). Windows computer names are \"<prefix>-<host key>\", at most 15 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{0,5}$", var.computer_name_prefix))
    error_message = "computer_name_prefix must be 1-6 lowercase letters or digits, starting with a letter."
  }
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the VMs, NICs and disks."
  type        = string
}

variable "tags" {
  description = "naming.tags. Contract tags (OS, Role, Domain_Controller) are added per host and cannot be overridden."
  type        = map(string)
  default     = {}
}

variable "subnet_id" {
  description = "Subnet for every host in this call."
  type        = string
}

variable "subnet_cidr" {
  description = "CIDR of subnet_id. Used to give dc, adc and rodc a predictable static IP when they set no private_ip."
  type        = string
}

variable "dc_ip_host_numbers" {
  description = "Host number inside subnet_cidr for each domain-controller role that sets no private_ip (cidrhost). Azure reserves .0-.3 and the last address."
  type        = map(number)
  default = {
    dc   = 10
    adc  = 11
    rodc = 12
  }
}

variable "hosts" {
  description = <<-EOT
    Windows hosts keyed by a stable host key (decision 6). The key is used in
    the computer name, so it is limited to 8 characters.

      role       : dc | adc | rodc | fileshare | web | client (case-sensitive,
                   becomes role_<value>). Exactly one dc: windows-adds builds
                   a forest on every role_dc host, so a second dc would build
                   a second forest. adc is the additional writable DC.
      size       : optional VM size, defaults to var.default_size
      zone       : optional availability zone
      private_ip : optional static IP. dc, adc and rodc are always static:
                   without one, they get cidrhost(subnet_cidr, dc_ip_host_numbers[role]).
      tags       : optional extra tags
  EOT
  type = map(object({
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    tags       = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for k, _ in var.hosts : can(regex("^[a-z][a-z0-9-]{0,7}$", k))])
    error_message = "Windows host keys must be 1-8 characters: lowercase letters, digits, hyphens, starting with a letter (15-character computer-name limit)."
  }

  validation {
    condition     = alltrue([for h in values(var.hosts) : contains(["dc", "adc", "rodc", "fileshare", "web", "client"], h.role)])
    error_message = "role must be one of dc, adc, rodc, fileshare, web, client (lowercase)."
  }

  validation {
    condition     = length(var.hosts) == 0 || length([for h in values(var.hosts) : h if h.role == "dc"]) == 1
    error_message = "Exactly one host must have role dc. A second dc would build a second forest; use adc for an additional writable DC."
  }

  validation {
    condition     = length([for h in values(var.hosts) : h if h.role == "adc"]) <= 1 && length([for h in values(var.hosts) : h if h.role == "rodc"]) <= 1
    error_message = "At most one adc and one rodc (each takes a fixed static IP from dc_ip_host_numbers)."
  }
}

variable "ad_domain_name" {
  description = "AD DNS domain to publish on every host in this call as the ADDomain tag, which the Ansible AD plays use as the forest to build or join. Empty (default) sets no tag and the plays fall back to alcor.co.in."
  type        = string
  default     = ""

  validation {
    condition     = var.ad_domain_name == "" || can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$", var.ad_domain_name))
    error_message = "ad_domain_name must be a lowercase DNS name with at least two labels, e.g. corp.example.com."
  }
}

variable "ad_netbios_name" {
  description = "NetBIOS domain name to publish as the ADNetBIOS tag. Empty sets no tag; the Ansible play then derives it from the first label of the domain."
  type        = string
  default     = ""

  validation {
    condition     = var.ad_netbios_name == "" || can(regex("^[A-Z0-9][A-Z0-9-]{0,14}$", var.ad_netbios_name))
    error_message = "ad_netbios_name must be 1-15 uppercase letters, digits or hyphens."
  }
}

variable "admin_username" {
  description = "Local administrator created by Azure. Must equal winrm_username in the credentials secret."
  type        = string
  default     = "zmsadmin"

  validation {
    condition = (
      length(var.admin_username) <= 20 &&
      !endswith(var.admin_username, ".") &&
      !contains(["administrator", "admin", "user", "user1", "test", "user2", "test1", "user3", "admin1", "1", "123", "a", "actuser", "adm", "admin2", "aspnet", "backup", "console", "david", "guest", "john", "owner", "root", "server", "sql", "support", "support_388945a0", "sys", "test2", "test3", "user4", "user5"], lower(var.admin_username))
    )
    error_message = "admin_username must be at most 20 characters, must not end in \".\", and must not be an Azure reserved name (administrator, admin, guest, root, ...)."
  }
}

variable "admin_password" {
  description = "Local administrator password. Must equal winrm_password in the credentials secret. Changing it REPLACES every Windows VM in this call (admin_password is ForceNew), including the domain controllers."
  type        = string
  sensitive   = true

  validation {
    condition = (
      length(var.admin_password) >= 8 && length(var.admin_password) <= 123 &&
      length([for re in ["[a-z]", "[A-Z]", "[0-9]", "[\\W_]"] : re if can(regex(re, var.admin_password))]) >= 3 &&
      !contains(["abc@123", "P@$$w0rd", "P@ssw0rd", "P@ssword123", "Pa$$word", "pass@word1", "Password!", "Password1", "Password22", "iloveyou!"], var.admin_password)
    )
    error_message = "admin_password must be 8-123 characters with 3 of: lowercase, uppercase, digit, symbol, and must not be one of Azure's banned values."
  }
}

variable "image" {
  description = "Windows Server 2022 Gen2 (supports Trusted Launch), as on AWS. 2022-datacenter-g2 confirmed in centralindia on 2026-10-16; 2025-datacenter-g2 is also available there."
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = optional(string, "latest")
  })
  default = { publisher = "MicrosoftWindowsServer", offer = "WindowsServer", sku = "2022-datacenter-g2" }
}

variable "default_size" {
  description = "VM size when a host sets none."
  type        = string
  default     = "Standard_B2ls_v2"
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

variable "patch_mode" {
  description = "Manual (default) leaves Windows Update off so no host reboots mid-class or mid-promotion; Ansible owns the hosts. AutomaticByOS turns Windows automatic updates on."
  type        = string
  default     = "Manual"

  validation {
    condition     = contains(["Manual", "AutomaticByOS"], var.patch_mode)
    error_message = "patch_mode must be Manual or AutomaticByOS."
  }
}

variable "identity_ids" {
  description = "User-assigned identities to attach. Empty attaches none."
  type        = list(string)
  default     = []
}

variable "bootstrap_winrm" {
  description = "Run winrm-bootstrap.ps1 through Run Command (decision 3). Without it Ansible cannot reach the hosts."
  type        = bool
  default     = true
}
