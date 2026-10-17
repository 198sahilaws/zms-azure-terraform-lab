# The ring-fenced estate: one VNet, a shared admin block (bastion, control
# node) and 2-3 environment rings of four tiers each. Ported from the AWS
# modules/estate-ringfenced.
#
# On AWS the fence was one lever inside compute-ubuntu (narrow vpc_cidr to the
# ring, re-admit the shared /24s via trusted_cidrs), which is why rings could
# only be Ubuntu. Here the fence lives entirely in network-ringfence's NSGs,
# so compute-linux needs no ring awareness beyond a per-host subnet and the
# AppEnv tag, and any distro works (var.tier_os).

resource "random_string" "suffix" {
  length  = 5
  lower   = true
  upper   = false
  numeric = true
  special = false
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
  source = "../network-ringfence"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  vnet_cidr             = var.vnet_cidr
  environments          = var.environments
  dns_servers           = var.dns_servers
  nat_gateway_sku       = var.nat_gateway_sku
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
  blocked_egress_rings  = var.blocked_egress_rings
}

module "ansible_control" {
  source = "../ansible-control"
  count  = var.enable_ansible_control ? 1 : 0

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = merge(module.naming.tags, { AppEnv = "shared" })

  subnet_id                    = module.network.management_subnet_id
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

locals {
  # One host per tier per ring, keyed "<ring>-<tier>" (decision 6: keyed by
  # name, so adding a ring never re-keys another ring's hosts). Role = tier,
  # AppEnv = ring, which yields Ansible groups role_<tier> and appenv_<ring>.
  ring_hosts = merge([
    for env in var.environments : {
      for tier in module.network.tiers : "${env}-${tier}" => {
        distro     = var.tier_os[tier].distro
        os_version = var.tier_os[tier].os_version
        role       = tier
        subnet_id  = module.network.ring_tier_subnet_ids[env][tier]
        tags       = { AppEnv = env }
        # Ring host key wins over the tier key, which applies in every ring.
        size = coalesce(lookup(var.vm_sizes, "${env}-${tier}", null), lookup(var.vm_sizes, tier, null), var.vm_size)
        zone = local.zone_for["${env}-${tier}"]
      }
    }
  ]...)

  infra_keys = ["ansible_control", "bastion", "windows_bastion"]
  ring_keys  = flatten([for env in var.environments : [for tier in module.network.tiers : { key = "${env}-${tier}", tier = tier }]])

  # Zone per instance: vm_zones by ring-host key, then by tier, then a stable
  # pick from availability_zones by a hash of the instance name, else none.
  # The hash keeps every other VM in place when a ring is appended.
  zone_for = merge(
    {
      for r in local.ring_keys : r.key => (
        contains(keys(var.vm_zones), r.key) ? (var.vm_zones[r.key] == "" ? null : var.vm_zones[r.key]) :
        contains(keys(var.vm_zones), r.tier) ? (var.vm_zones[r.tier] == "" ? null : var.vm_zones[r.tier]) :
        length(var.availability_zones) == 0 ? null :
        var.availability_zones[parseint(substr(md5(r.key), 0, 6), 16) % length(var.availability_zones)]
      )
    },
    {
      for k in local.infra_keys : k => (
        contains(keys(var.vm_zones), k) ? (var.vm_zones[k] == "" ? null : var.vm_zones[k]) :
        length(var.availability_zones) == 0 ? null :
        var.availability_zones[parseint(substr(md5(k), 0, 6), 16) % length(var.availability_zones)]
      )
    },
  )

  infra = {
    for k in local.infra_keys : k => {
      size = lookup(var.vm_sizes, k, var.vm_size)
      zone = local.zone_for[k]
    }
  }
}

check "vm_sizes_and_zones_keys" {
  assert {
    condition = length(setsubtract(
      setunion(keys(var.vm_sizes), keys(var.vm_zones)),
      setunion([for r in local.ring_keys : r.key], module.network.tiers, local.infra_keys),
    )) == 0
    error_message = "vm_sizes / vm_zones contain keys that match no instance or tier: ${join(", ", setsubtract(setunion(keys(var.vm_sizes), keys(var.vm_zones)), setunion([for r in local.ring_keys : r.key], module.network.tiers, local.infra_keys)))}."
  }
}

module "rings" {
  source = "../compute-linux"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  ssh_public_key               = module.keypair.public_key_openssh
  default_size                 = var.vm_size
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch

  hosts = local.ring_hosts

  depends_on = [module.network]
}

module "bastion" {
  source = "../bastion"
  count  = var.create_linux_bastion ? 1 : 0

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = merge(module.naming.tags, { AppEnv = "shared" })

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
  tags                 = merge(module.naming.tags, { AppEnv = "shared" })

  subnet_id                    = module.network.public_subnet_id
  bastion_allowed_cidrs        = var.bastion_allowed_cidrs
  admin_username               = var.windows_admin_username
  admin_password               = var.windows_admin_password
  size                         = local.infra.windows_bastion.size
  zone                         = local.infra.windows_bastion.zone
  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch
  patch_mode                   = var.windows_bastion_patch_mode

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

  # Keys "<ring>-<tier>" are known at plan time (the AWS roles_by_key trick).
  a_records = var.dns_host_aliases ? module.rings.private_ips : {}
}

# ---------------------------------------------------------------------------
# Operator files: connection details (shared template) and the fence check.
# ---------------------------------------------------------------------------

locals {
  connection_details = templatefile("${path.module}/../estate/connection-details.tftpl", {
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
    linux_hosts    = module.rings.hosts
    windows_hosts  = {}
    key_vault_name = module.secrets.key_vault_name
    secret_name    = module.secrets.secret_name
    dns_zone       = var.private_dns_zone_name
    nat_public_ip  = join("", compact([module.network.nat_public_ip]))
  })

  fence_check = templatefile("${path.module}/verify-ring-fence.sh.tftpl", {
    hosts = { for k, h in module.rings.hosts : k => { ip = h.private_ip, ring = local.ring_hosts[k].tags.AppEnv } }
  })
}

resource "local_file" "connection_details" {
  count = var.write_connection_details ? 1 : 0

  content         = local.connection_details
  filename        = "${path.root}/connection-details.txt"
  file_permission = "0644"
}

resource "local_file" "fence_check" {
  count = var.write_connection_details ? 1 : 0

  content         = local.fence_check
  filename        = "${path.root}/verify-ring-fence.sh"
  file_permission = "0755"
}
