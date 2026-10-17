variable "subscription_id" {
  description = "Target subscription. Null uses ARM_SUBSCRIPTION_ID or the az CLI default."
  type        = string
  default     = null
}

variable "resource_providers_to_register" {
  description = "Resource providers to register on first init (azurerm 5.x registers none by default)."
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
  description = "naming prefix."
  type        = string
  default     = "zms"
}

variable "environment" {
  description = "naming environment. \"fdn\" keeps this test estate apart from the four real deployments."
  type        = string
  default     = "fdn"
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
  description = "VNet address space. Default matches the AWS web-app deployment, so the tier subnets should be 10.191.0.0/24, .10.0/24, .20.0/24 and .30.0/24."
  type        = string
  default     = "10.191.0.0/16"
}

variable "bastion_allowed_cidrs" {
  description = "Your public IP as a /32 (or office ranges). No default."
  type        = list(string)
}

variable "vm_size" {
  description = "Size for the control node and workloads. Must support encryption at host and Trusted Launch (see README pre-flight)."
  type        = string
  default     = "Standard_B2s_v2"
}

variable "control_repo_url" {
  description = "Ansible repo URL for the control node. Empty (default) = no automation: the bootstrap exits cleanly, which is enough for the step-4 gate."
  type        = string
  default     = ""
}

variable "control_repo_branch" {
  description = "Branch the control node tracks."
  type        = string
  default     = "main"
}

variable "linux_hosts" {
  description = "Workload hosts for compute-linux. Step 4 uses one Ubuntu web host; step 5 adds RHEL and SLES."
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
  }
}

variable "windows_hosts" {
  description = "Windows hosts for compute-windows. Empty by default; step 6 adds them (see terraform.tfvars.example)."
  type = map(object({
    role       = string
    size       = optional(string)
    zone       = optional(string)
    private_ip = optional(string)
    tags       = optional(map(string), {})
  }))
  default = {}
}

variable "create_linux_bastion" {
  description = "Build the Linux SSH bastion in the public subnet."
  type        = bool
  default     = true
}

variable "create_windows_bastion" {
  description = "Build the Windows RDP bastion in the public subnet."
  type        = bool
  default     = false
}

variable "windows_admin_username" {
  description = "Becomes winrm_username in the secret."
  type        = string
  default     = "zmsadmin"
}

variable "windows_admin_password" {
  description = "Becomes winrm_password in the secret. Required. Set it in secrets.auto.tfvars (git-ignored) or TF_VAR_windows_admin_password."
  type        = string
  sensitive   = true
}
