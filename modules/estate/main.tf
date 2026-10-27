# One estate: everything a flat deployment (adds, web-app, custom) builds.
# Ported from the AWS modules/estate, which composed thirteen leaf modules.
#
# Order of trust: identities and role assignments are created before any VM,
# and the control node waits for them and for the NAT association, so its
# first cloud-init run can reach ARM, Key Vault and apt.

resource "random_string" "suffix" {
  length  = 5
  lower   = true
  upper   = false
  numeric = true
  special = false
}

# ---------------------------------------------------------------------------
# Per-instance size and zone
# ---------------------------------------------------------------------------

locals {
  infra_keys = ["ansible_control", "bastion", "windows_bastion"]

  # Zone per instance: the host's own zone, then vm_zones, then a stable pick
  # from availability_zones by a hash of the instance name (so adding or
  # removing an instance never moves another), else no zone.
  auto_zone = {
    for k in concat(keys(var.linux_hosts), keys(var.windows_hosts), local.infra_keys) : k => (
      length(var.availability_zones) == 0 ? null :
      var.availability_zones[parseint(substr(md5(k), 0, 6), 16) % length(var.availability_zones)]
    )
  }
  zone_for = {
    for k, z in local.auto_zone : k => (
      contains(keys(var.vm_zones), k) ? (var.vm_zones[k] == "" ? null : var.vm_zones[k]) : z
    )
  }

  # subnet (a name) becomes the subnet_id compute-linux takes; null keeps
  # the module default, private-app.
  linux_hosts = {
    for k, h in var.linux_hosts : k => merge(h, {
      size      = coalesce(h.size, lookup(var.vm_sizes, k, null), var.vm_size)
      zone      = h.zone != null ? h.zone : local.zone_for[k]
      subnet_id = h.subnet != null ? module.network.subnet_ids[h.subnet] : null
    })
  }
  windows_hosts = {
    for k, h in var.windows_hosts : k => merge(h, {
      size = coalesce(h.size, lookup(var.vm_sizes, k, null), var.vm_size)
      zone = h.zone != null ? h.zone : local.zone_for[k]
    })
  }

  infra = {
    for k in local.infra_keys : k => {
      size = lookup(var.vm_sizes, k, var.vm_size)
      zone = local.zone_for[k]
    }
  }
}

module "naming" {
  source = "../naming"

  prefix      = var.prefix
  environment = var.environment
  suffix      = random_string.suffix.result
  owner       = var.owner
  project     = var.project
  cost_center = var.cost_center
  tags        = var.tags
}

resource "azurerm_resource_group" "this" {
  name     = module.naming.resource_group_name
  location = var.location
  tags     = module.naming.tags
}

data "azurerm_client_config" "current" {}

module "keypair" {
  source = "../keypair"

  key_name = "${module.naming.base_name}-ansible-${module.naming.suffix}"
}

module "identity" {
  source = "../identity"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  resource_group_id   = azurerm_resource_group.this.id
  tags                = module.naming.tags

  create_control_identity = var.enable_ansible_control
}

module "secrets" {
  source = "../secrets"

  key_vault_name      = module.naming.key_vault_name
  secret_name         = module.naming.secret_name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  attach_secrets_policy = var.enable_ansible_control
  reader_principal_id   = var.enable_ansible_control ? module.identity.control_principal_id : ""

  populate_ansible_secret = var.populate_ansible_secret
  ssh_private_key         = module.keypair.private_key_pem
  winrm_username          = var.windows_admin_username
  winrm_password          = var.windows_admin_password
  dsrm_password           = var.dsrm_password
  domain_join_username    = var.domain_join_username
  domain_join_password    = var.domain_join_password
  mysql_root_password     = var.mysql_root_password
  servicedesk_db_password = var.servicedesk_db_password
  samba_password          = var.samba_password
  zms_app_db_password     = var.zms_app_db_password
}

module "network" {
  source = "../network"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  vnet_cidr                 = var.vnet_cidr
  subnet_newbits            = var.subnet_newbits
  create_private_eks_subnet = var.create_private_eks_subnet
  extra_subnets             = var.extra_subnets
  nat_gateway_sku           = var.nat_gateway_sku
  dns_servers               = var.dns_servers
  bastion_allowed_cidrs     = var.bastion_allowed_cidrs
}

module "ansible_control" {
  source = "../ansible-control"
  count  = var.enable_ansible_control ? 1 : 0

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  subnet_id                    = module.network.subnet_ids[var.control_subnet]
  size                         = local.infra.ansible_control.size
  zone                         = local.infra.ansible_control.zone
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch
  ssh_public_key               = module.keypair.public_key_openssh
  identity_id                  = module.identity.control_identity_id

  identity_client_id       = module.identity.control_client_id
  subscription_id          = data.azurerm_client_config.current.subscription_id
  inventory_resource_group = azurerm_resource_group.this.name
  key_vault_name           = module.secrets.key_vault_name
  secret_name              = module.secrets.secret_name
  estate                   = module.naming.environment
  control_repo_url         = var.control_repo_url
  control_repo_branch      = var.control_repo_branch
  reconverge_minutes       = var.reconverge_minutes

  depends_on = [module.secrets, module.identity, module.network]
}

module "linux" {
  source = "../compute-linux"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  subnet_id                    = module.network.private_app_subnet_id
  ssh_public_key               = module.keypair.public_key_openssh
  default_size                 = var.vm_size
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch

  hosts = local.linux_hosts

  depends_on = [module.network]
}

module "windows" {
  source = "../compute-windows"

  base_name            = module.naming.base_name
  suffix               = module.naming.suffix
  computer_name_prefix = module.naming.computer_name_prefix
  location             = azurerm_resource_group.this.location
  resource_group_name  = azurerm_resource_group.this.name
  tags                 = module.naming.tags

  subnet_id                    = module.network.subnet_ids[var.windows_subnet]
  subnet_cidr                  = module.network.subnet_cidrs[var.windows_subnet]
  default_size                 = var.vm_size
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch
  patch_mode                   = var.windows_patch_mode

  admin_username = var.windows_admin_username
  admin_password = var.windows_admin_password

  ad_domain_name  = var.publish_ad_domain ? var.ad_domain_name : ""
  ad_netbios_name = var.publish_ad_domain ? var.ad_netbios_name : ""

  hosts = local.windows_hosts

  depends_on = [module.network]
}

module "bastion" {
  source = "../bastion"
  count  = var.create_linux_bastion ? 1 : 0

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  subnet_id                    = module.network.public_subnet_id
  bastion_allowed_cidrs        = var.bastion_allowed_cidrs
  ssh_public_key               = module.keypair.public_key_openssh
  size                         = local.infra.bastion.size
  zone                         = local.infra.bastion.zone
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch

  depends_on = [module.network]
}

module "bastion_windows" {
  source = "../bastion-windows"
  count  = var.create_windows_bastion ? 1 : 0

  base_name            = module.naming.base_name
  suffix               = module.naming.suffix
  computer_name_prefix = module.naming.computer_name_prefix
  location             = azurerm_resource_group.this.location
  resource_group_name  = azurerm_resource_group.this.name
  tags                 = module.naming.tags

  subnet_id                    = module.network.public_subnet_id
  bastion_allowed_cidrs        = var.bastion_allowed_cidrs
  admin_username               = var.windows_admin_username
  admin_password               = var.windows_admin_password
  size                         = local.infra.windows_bastion.size
  zone                         = local.infra.windows_bastion.zone
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch

  depends_on = [module.network]
}

module "dns" {
  source = "../dns"
  count  = var.private_dns_zone_name != "" ? 1 : 0

  zone_name           = var.private_dns_zone_name
  resource_group_name = azurerm_resource_group.this.name
  vnet_id             = module.network.vnet_id
  link_name           = "${module.naming.base_name}-dnslink-${module.naming.suffix}"
  tags                = module.naming.tags

  # Keys come from the host maps, so they are known at plan time.
  a_records = var.dns_host_aliases ? merge(module.linux.private_ips, module.windows.private_ips) : {}
}

# A Private DNS zone named like the AD forest, linked to a VNet with a dc,
# would answer for the forest name instead of the domain controllers.
check "dns_zone_vs_ad_forest" {
  assert {
    condition = !(
      lower(var.private_dns_zone_name) == lower(var.ad_domain_name) &&
      length([for h in values(var.windows_hosts) : h if h.role == "dc"]) > 0
    )
    error_message = "private_dns_zone_name equals the AD forest name (${var.ad_domain_name}) and this estate has a dc. Use a different zone name, or none, so the domain controllers stay authoritative."
  }
}

# The forest root DC turns the Windows admin account into a domain account
# with windows_admin_password, and Ansible makes it a Domain Admin. Naming that
# account as the domain-join account with a DIFFERENT password makes every
# join and promotion fail after several minutes of retries. A warning, not an
# error: the account's domain password may have been changed on purpose after
# the forest was built. Leaving both domain_join_* empty avoids the coupling
# (Ansible then uses the admin account and its own password).
check "domain_join_matches_admin_password" {
  assert {
    condition = !(
      var.domain_join_username != "" &&
      lower(replace(replace(var.domain_join_username, "/^.*\\\\/", ""), "/@.*$/", "")) == lower(var.windows_admin_username) &&
      var.domain_join_password != var.windows_admin_password
    )
    error_message = "domain_join_username names the Windows admin account (${var.windows_admin_username}), but domain_join_password differs from windows_admin_password. The forest root DC carries that account into the domain with windows_admin_password, so domain joins and ADC/RODC promotion will be refused. Leave domain_join_username and domain_join_password empty to use the admin account, set domain_join_password to windows_admin_password, or name a different domain account."
  }
}

# A key in vm_sizes or vm_zones that names no instance is almost always a typo
# (it would silently fall back to the default). Warn rather than fail, so a
# shared tfvars can still list instances another deployment does not build.
check "vm_sizes_and_zones_keys" {
  assert {
    condition = length(setsubtract(
      setunion(keys(var.vm_sizes), keys(var.vm_zones)),
      setunion(keys(var.linux_hosts), keys(var.windows_hosts), local.infra_keys),
    )) == 0
    error_message = "vm_sizes / vm_zones contain keys that match no instance: ${join(", ", setsubtract(setunion(keys(var.vm_sizes), keys(var.vm_zones)), setunion(keys(var.linux_hosts), keys(var.windows_hosts), local.infra_keys)))}. Valid keys: ${join(", ", concat(sort(keys(var.linux_hosts)), sort(keys(var.windows_hosts)), local.infra_keys))}."
  }
}

# ---------------------------------------------------------------------------
# connection-details.txt: how to reach everything. No secrets.
# ---------------------------------------------------------------------------

locals {
  # templatefile() rejects null values. join("", compact([x])) turns null
  # (a disabled bastion, no public IP) into "", which the template tests for.
  connection_details = templatefile("${path.module}/connection-details.tftpl", {
    environment    = var.environment
    resource_group = azurerm_resource_group.this.name
    location       = var.location
    key_path       = join("", compact([module.keypair.private_key_path]))
    bastion_ip     = join("", compact([one(module.bastion[*].public_ip)]))
    bastion_user   = join("", compact([one(module.bastion[*].admin_username)]))
    win_bastion_ip = join("", compact([one(module.bastion_windows[*].public_ip)]))
    windows_user   = var.windows_admin_username
    control_name   = join("", compact([one(module.ansible_control[*].vm_name)]))
    control_ip     = join("", compact([one(module.ansible_control[*].private_ip)]))
    linux_hosts    = module.linux.hosts
    windows_hosts  = module.windows.hosts
    key_vault_name = module.secrets.key_vault_name
    secret_name    = module.secrets.secret_name
    dns_zone       = var.private_dns_zone_name
    nat_public_ip  = join("", compact([module.network.nat_public_ip]))
  })
}

resource "local_file" "connection_details" {
  count = var.write_connection_details ? 1 : 0

  content         = local.connection_details
  filename        = "${path.root}/connection-details.txt"
  file_permission = "0644"
}
