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

# ---------------------------------------------------------------------------
# Address plan
# ---------------------------------------------------------------------------

variable "vnet_cidr" {
  description = "VNet address space, e.g. 10.191.0.0/16. Tier subnets are carved from it with cidrsubnet(vnet_cidr, subnet_newbits, offset), the same arithmetic as the AWS build."
  type        = string

  validation {
    condition     = can(cidrhost(var.vnet_cidr, 0)) && !strcontains(var.vnet_cidr, ":")
    error_message = "vnet_cidr must be an IPv4 CIDR block."
  }
}

variable "subnet_newbits" {
  description = "Bits added to the VNet prefix for each tier subnet. 8 turns a /16 into /24s, as on AWS. Must leave room for offset 30 (at least 5 bits) and give subnets of /29 or larger."
  type        = number
  default     = 8

  validation {
    condition     = var.subnet_newbits >= 5 && var.subnet_newbits <= 12
    error_message = "subnet_newbits must be between 5 and 12."
  }

  # Cross-variable validation needs Terraform 1.9+.
  validation {
    condition     = tonumber(split("/", var.vnet_cidr)[1]) + var.subnet_newbits <= 29
    error_message = "vnet_cidr prefix length plus subnet_newbits must be 29 or less: Azure's smallest subnet is /29."
  }
}

variable "public_subnet_cidr" {
  description = "Override for the public tier. Null uses cidrsubnet(vnet_cidr, subnet_newbits, 0)."
  type        = string
  default     = null
}

variable "private_app_subnet_cidr" {
  description = "Override for the private-app tier. Null uses offset 10."
  type        = string
  default     = null
}

variable "private_eks_subnet_cidr" {
  description = "Override for the private-eks tier. Null uses offset 20."
  type        = string
  default     = null
}

variable "management_subnet_cidr" {
  description = "Override for the management tier. Null uses offset 30."
  type        = string
  default     = null
}

variable "extra_subnets" {
  description = <<-EOT
    Subnets beyond the four tiers, keyed by name, e.g.
      { identity = { offset = 40 } }  ->  cidrsubnet(vnet_cidr, subnet_newbits, 40)
    cidr instead of offset gives an explicit block. Each one gets its own NSG
    (flat model: only the AllowVnetInBound default) and the NAT Gateway, like
    the tiers, and appears in subnet_ids / subnet_cidrs under its name.
    Offsets 0, 10, 20 and 30 belong to the tiers.
  EOT
  type = map(object({
    offset = optional(number)
    cidr   = optional(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for n in keys(var.extra_subnets) : can(regex("^[a-z][a-z0-9-]{1,20}$", n)) && !contains(["public", "private-app", "private-eks", "management"], n)])
    error_message = "extra_subnets names must be 2-21 lowercase letters, digits or hyphens, start with a letter, and not reuse a tier name (public, private-app, private-eks, management)."
  }

  validation {
    condition     = alltrue([for s in values(var.extra_subnets) : (s.offset == null) != (s.cidr == null)])
    error_message = "Each extra_subnets entry needs exactly one of offset or cidr."
  }

  validation {
    condition = alltrue([for s in values(var.extra_subnets) : s.offset == null ? can(cidrhost(s.cidr, 0)) : (
      floor(s.offset) == s.offset && s.offset >= 0 && s.offset < pow(2, var.subnet_newbits) && !contains([0, 10, 20, 30], s.offset)
    )])
    error_message = "extra_subnets offsets must be whole numbers inside the VNet (below 2^subnet_newbits) and not 0, 10, 20 or 30 (the tiers); a cidr must be a valid CIDR block."
  }

  validation {
    condition     = length(compact([for s in values(var.extra_subnets) : s.offset == null ? "" : tostring(s.offset)])) == length(distinct(compact([for s in values(var.extra_subnets) : s.offset == null ? "" : tostring(s.offset)])))
    error_message = "Two extra_subnets entries use the same offset."
  }
}

variable "create_private_eks_subnet" {
  description = "Create the private-eks tier. Reserved capacity, as on AWS: nothing lands there today. The name is kept for parity with the AWS address plan."
  type        = bool
  default     = true
}

variable "dns_servers" {
  description = "Custom DNS servers for the VNet. Empty uses Azure-provided DNS. The adds deployment may point this at the domain controllers once they exist."
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Egress and access
# ---------------------------------------------------------------------------

variable "enable_nat_gateway" {
  description = "Create one NAT Gateway and associate it with every subnet. Subnets are created with default outbound access disabled, so without this nothing in the VNet reaches the internet except VMs with their own public IP."
  type        = bool
  default     = true
}

variable "nat_gateway_sku" {
  description = "NAT Gateway SKU: Standard or StandardV2."
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Standard", "StandardV2"], var.nat_gateway_sku)
    error_message = "nat_gateway_sku must be Standard or StandardV2."
  }
}

variable "nat_idle_timeout_minutes" {
  description = "NAT Gateway TCP idle timeout, 4-120 minutes."
  type        = number
  default     = 4

  validation {
    condition     = var.nat_idle_timeout_minutes >= 4 && var.nat_idle_timeout_minutes <= 120
    error_message = "nat_idle_timeout_minutes must be between 4 and 120."
  }
}

variable "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to reach the bastions (tcp/22 and tcp/3389) through the public subnet NSG. No default, as on AWS. The bastion modules narrow this again with a NIC-level NSG per host."
  type        = list(string)

  validation {
    condition     = length(var.bastion_allowed_cidrs) > 0
    error_message = "bastion_allowed_cidrs must contain at least one CIDR."
  }

  validation {
    condition     = alltrue([for c in var.bastion_allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "Every entry in bastion_allowed_cidrs must be a CIDR block, e.g. 203.0.113.10/32."
  }
}
