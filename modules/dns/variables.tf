variable "zone_name" {
  description = "Private DNS zone name, e.g. alcor.co.in or webapp.internal.local."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", var.zone_name))
    error_message = "zone_name must be a lowercase DNS domain name."
  }
}

variable "resource_group_name" {
  description = "Resource group for the zone and its link."
  type        = string
}

variable "vnet_id" {
  description = "VNet to link. Auto-registration is enabled on this link."
  type        = string
}

variable "link_name" {
  description = "Name of the VNet link."
  type        = string
}

variable "registration_enabled" {
  description = "Auto-register every VM's primary NIC in the zone, named by the VM's computer name. Replaces the AWS per-host A records. A VNet can auto-register into only one zone."
  type        = bool
  default     = true
}

variable "a_records" {
  description = "Extra A records, name => IP (e.g. host-key aliases such as \"web\"). Keys must be known at plan time; values may be unknown."
  type        = map(string)
  default     = {}
}

variable "ttl" {
  description = "TTL in seconds for a_records."
  type        = number
  default     = 300
}

variable "tags" {
  description = "naming.tags."
  type        = map(string)
  default     = {}
}
