variable "base_name" {
  description = "naming.base_name."
  type        = string
}

variable "suffix" {
  description = "naming.suffix."
  type        = string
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
  description = "naming.tags. Contract tags (OS, Distro, OSVersion, Role) are added per host and cannot be overridden."
  type        = map(string)
  default     = {}
}

variable "subnet_id" {
  description = "Default subnet for hosts that set no subnet_id of their own (normally network.private_app_subnet_id). Azure subnets span the region, so there is no per-AZ round-robin as on AWS."
  type        = string
  default     = null
}

variable "hosts" {
  description = <<-EOT
    Linux hosts, keyed by a stable host key (decision 6). The key becomes part
    of the VM name, so adding, removing or reordering entries never re-keys
    other hosts, unlike the AWS list-position keys.

      distro     : ubuntu | rhel | sles
      os_version : ubuntu 22.04 | 24.04 | 26.04 (omit = 24.04), rhel 8 | 9 | 10,
                   sles 15 | 16
      role       : db | web | middleware | fileshare | client (case-sensitive:
                   it becomes the role_<value> Ansible group)
      size       : optional VM size, defaults to var.default_size
      zone       : optional availability zone ("1", "2", "3")
      private_ip : optional static private IP inside the subnet
      subnet_id  : optional per-host subnet (ring tiers); defaults to var.subnet_id
      tags       : optional extra tags (e.g. AppEnv for ring-fenced hosts)
  EOT
  type = map(object({
    distro     = string
    os_version = optional(string)
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    subnet_id  = optional(string)
    tags       = optional(map(string), {})
  }))

  validation {
    condition     = var.subnet_id != null || alltrue([for h in values(var.hosts) : h.subnet_id != null])
    error_message = "Every host needs a subnet: set var.subnet_id, or subnet_id on each host."
  }

  validation {
    condition     = alltrue([for k, _ in var.hosts : can(regex("^[a-z][a-z0-9-]{0,22}$", k))])
    error_message = "Host keys must be 1-23 characters: lowercase letters, digits, hyphens, starting with a letter."
  }

  validation {
    condition     = alltrue([for h in values(var.hosts) : contains(["ubuntu", "rhel", "sles"], h.distro)])
    error_message = "distro must be ubuntu, rhel or sles. Amazon Linux was removed (decision 1)."
  }

  validation {
    condition = alltrue([for h in values(var.hosts) : (
      h.distro == "ubuntu" ? contains(["22.04", "24.04", "26.04"], coalesce(h.os_version, "24.04")) :
      h.distro == "rhel" ? contains(["8", "9", "10"], coalesce(h.os_version, "-")) :
      contains(["15", "16"], coalesce(h.os_version, "-"))
    )])
    error_message = "os_version must be 22.04, 24.04 or 26.04 for ubuntu (omit for 24.04), 8, 9 or 10 for rhel, and 15 or 16 for sles."
  }

  validation {
    condition     = alltrue([for h in values(var.hosts) : contains(["db", "web", "middleware", "fileshare", "client"], h.role)])
    error_message = "role must be one of db, web, middleware, fileshare, client (lowercase, used verbatim as an Ansible group name)."
  }
}

variable "ssh_public_key" {
  description = "keypair.public_key_openssh. One key for the whole estate, as on AWS."
  type        = string
}

variable "admin_usernames" {
  description = "Login user per distro. Azure images have no built-in ubuntu or ec2-user account; Terraform creates whichever is named here. These must equal ansible_user in the Ansible repo's group_vars/distro_<distro>.yml."
  type        = map(string)
  default = {
    ubuntu = "ubuntu"
    rhel   = "ec2-user"
    sles   = "ec2-user"
  }
}

variable "images" {
  description = <<-EOT
    Marketplace image per distro/version key. Confirm before first use with
      az vm image list --publisher <publisher> --offer <offer> --sku <sku> --all -o table
    RHEL and SLES entries confirmed in centralindia on 2026-10-16 with
      az vm image list-skus -l <region> -p <publisher> -f <offer> -o table
    RHEL uses the rolling "N-lvm-gen2" SKUs (latest minor release); pin a
    minor with e.g. "9_8-gen2" if a class needs a fixed version.
    ubuntu-22.04 is Canonical's Jammy Gen2 image, confirmed in centralindia on
    2026-10-22 (latest 22.04.202610170). ubuntu-26.04 (offer ubuntu-26_04-lts,
    SKU server = Gen2) confirmed in centralindia on 2026-10-22 (latest
    26.04.202610210). Not -daily and not server-gen1: Trusted Launch needs
    Gen2. Its MySQL is 8.4, which the Ansible repo handles in ubuntu-mysql.yml
    (mysql_native_password is off by default there).
  EOT
  type = map(object({
    publisher = string
    offer     = string
    sku       = string
    version   = optional(string, "latest")
  }))
  default = {
    "ubuntu-22.04" = { publisher = "Canonical", offer = "0001-com-ubuntu-server-jammy", sku = "22_04-lts-gen2" }
    "ubuntu-24.04" = { publisher = "Canonical", offer = "ubuntu-24_04-lts", sku = "server" }
    "ubuntu-26.04" = { publisher = "Canonical", offer = "ubuntu-26_04-lts", sku = "server" }
    "rhel-8"       = { publisher = "RedHat", offer = "RHEL", sku = "8-lvm-gen2" }
    "rhel-9"       = { publisher = "RedHat", offer = "RHEL", sku = "9-lvm-gen2" }
    "rhel-10"      = { publisher = "RedHat", offer = "RHEL", sku = "10-lvm-gen2" }
    "sles-15"      = { publisher = "SUSE", offer = "sles-15-sp7", sku = "gen2" }
    "sles-16"      = { publisher = "SUSE", offer = "sles-16-0-x86-64", sku = "gen2" }
  }
}

variable "default_size" {
  description = "VM size when a host sets none. Must support encryption at host and Trusted Launch if those are enabled."
  type        = string
  default     = "Standard_B2ls_v2"
}

variable "os_disk_storage_account_type" {
  description = "OS disk type. StandardSSD_LRS for lab cost; Premium_LRS if you need it."
  type        = string
  default     = "StandardSSD_LRS"

  validation {
    condition     = contains(["Standard_LRS", "StandardSSD_LRS", "Premium_LRS", "StandardSSD_ZRS", "Premium_ZRS"], var.os_disk_storage_account_type)
    error_message = "Unsupported os_disk_storage_account_type."
  }
}

variable "os_disk_size_gb" {
  description = "OS disk size. Null keeps the image default."
  type        = number
  default     = null
}

variable "encryption_at_host_enabled" {
  description = "Encryption at host (decision 2). Needs the EncryptionAtHost feature registered on the subscription and a VM size that supports it."
  type        = bool
  default     = true
}

variable "trusted_launch" {
  description = "Secure Boot and vTPM. All default images are Gen2 and support it."
  type        = bool
  default     = true
}

variable "identity_ids" {
  description = "User-assigned identities to attach (e.g. identity.workload_identity_id). Empty attaches none."
  type        = list(string)
  default     = []
}

variable "custom_data" {
  description = "Optional cloud-config applied to every host in this call. Changing it replaces the VMs, the Azure equivalent of user_data_replace_on_change. Null sends none: the AWS payloads only enabled the SSM agent, which has no Azure counterpart."
  type        = string
  default     = null
}
