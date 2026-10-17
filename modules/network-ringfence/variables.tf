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
  description = "Resource group for all network resources."
  type        = string
}

variable "tags" {
  description = "naming.tags."
  type        = map(string)
  default     = {}
}

variable "vnet_cidr" {
  description = "VNet address space, e.g. 10.90.0.0/16. Split as on AWS: cidrsubnet(vnet, 4, 0) is the shared supernet, ring i gets cidrsubnet(vnet, 4, i + 1), and each ring's tier t gets cidrsubnet(ring, 4, t)."
  type        = string

  validation {
    condition     = can(cidrhost(var.vnet_cidr, 0)) && !strcontains(var.vnet_cidr, ":") && tonumber(split("/", var.vnet_cidr)[1]) <= 21
    error_message = "vnet_cidr must be an IPv4 CIDR of /21 or larger: two 4-bit splits must still leave /29 subnets."
  }
}

variable "environments" {
  description = <<-EOT
    Ring names, 2-3 entries of 2-12 lowercase letters/digits (AWS validation).
    LIST POSITION DETERMINES THE ADDRESS BLOCK, as on AWS: appending a ring is
    safe; reordering or removing one changes every later ring's CIDR, which
    Azure cannot apply to subnets that hold NICs. Treat the list as append-only.
  EOT
  type        = list(string)

  validation {
    condition     = length(var.environments) >= 2 && length(var.environments) <= 3
    error_message = "environments must have 2 or 3 entries."
  }

  validation {
    condition     = alltrue([for e in var.environments : can(regex("^[a-z0-9]{2,12}$", e))])
    error_message = "Each environment must be 2-12 lowercase letters or digits."
  }

  validation {
    condition     = length(distinct(var.environments)) == length(var.environments)
    error_message = "environments must be unique."
  }
}

variable "dns_servers" {
  description = "Custom VNet DNS servers. Empty uses Azure DNS."
  type        = list(string)
  default     = []
}

variable "enable_nat_gateway" {
  description = "One NAT Gateway for every subnet (AWS: single_nat_gateway = true by default here)."
  type        = bool
  default     = true
}

variable "nat_gateway_sku" {
  description = "Standard or StandardV2."
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Standard", "StandardV2"], var.nat_gateway_sku)
    error_message = "nat_gateway_sku must be Standard or StandardV2."
  }
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to the bastion through the public subnet NSG. No default."
  type        = list(string)

  validation {
    condition     = length(var.bastion_allowed_cidrs) > 0 && alltrue([for c in var.bastion_allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "bastion_allowed_cidrs must contain at least one CIDR block."
  }
}

variable "blocked_egress_rings" {
  description = "Rings whose internet egress is cut: their route table gets 0.0.0.0/0 -> None. This is the Azure use of the per-ring route tables that AWS created for the same purpose but never used. Intra-VNet traffic is unaffected."
  type        = set(string)
  default     = []
}
