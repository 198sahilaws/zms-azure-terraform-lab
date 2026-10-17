# Zero-resource module: computes names and the standard tag map for one estate.
# Ported from the AWS `naming` module, plus the Azure-specific names that have
# length or character limits AWS did not impose.

locals {
  # "zms-webapp": prefix for ordinary resource names.
  base_name = "${var.prefix}-${var.environment}"

  # "zmswebapp": hyphen-free form for names with tight character rules.
  # Both inputs are validated to [a-z0-9], so no further cleaning is needed.
  compact_base = "${var.prefix}${var.environment}"

  standard_tags = {
    Environment = var.environment
    Owner       = var.owner
    Project     = var.project
    ManagedBy   = "Terraform"
    CostCenter  = var.cost_center
  }

  # ManagedBy is re-asserted last: it is a contract value, and a caller-supplied
  # tag must not be able to change it.
  tags = merge(local.standard_tags, var.tags, { ManagedBy = "Terraform" })

  resource_group_name = "${local.base_name}-rg-${var.suffix}"

  # Key Vault names are globally unique, 3-24 characters, letters, digits and
  # hyphens, starting with a letter. "kv" + up to (22 - suffix) characters of
  # the compact base + suffix is at most 24 and always starts with a letter.
  key_vault_name = "kv${substr(local.compact_base, 0, 22 - length(var.suffix))}${var.suffix}"

  # Key Vault secret names allow only letters, digits and hyphens. The AWS name
  # ("<prefix>-<env>/ansible-credentials-<suffix>") contains "/" and is invalid here.
  secret_name = "${local.base_name}-ansible-credentials-${var.suffix}"

  # Windows computer_name (NetBIOS) is capped at 15 characters. compute-windows
  # builds "<this>-<role>" with the role cut to 8 characters, so this prefix is
  # capped at 6. The Azure resource name itself can stay long.
  computer_name_prefix = substr(local.compact_base, 0, 6)
}
