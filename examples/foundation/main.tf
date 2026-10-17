# Step 2-6 checks: naming, keypair, identity, secrets, the network, the
# Ansible control node, Linux and Windows workloads and the bastions.
# Superseded by modules/estate; delete this directory then.

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 5
  lower   = true
  upper   = false
  numeric = true
  special = false
}

module "naming" {
  source = "../../modules/naming"

  prefix      = var.prefix
  environment = var.environment
  suffix      = random_string.suffix.result
  owner       = var.owner
  cost_center = var.cost_center
  tags        = var.tags
}

resource "azurerm_resource_group" "this" {
  name     = module.naming.resource_group_name
  location = var.location
  tags     = module.naming.tags
}

module "keypair" {
  source = "../../modules/keypair"

  key_name = "${module.naming.base_name}-ansible-${module.naming.suffix}"
}

module "identity" {
  source = "../../modules/identity"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  resource_group_id   = azurerm_resource_group.this.id
  tags                = module.naming.tags
}

module "secrets" {
  source = "../../modules/secrets"

  key_vault_name      = module.naming.key_vault_name
  secret_name         = module.naming.secret_name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  attach_secrets_policy = true
  reader_principal_id   = module.identity.control_principal_id

  ssh_private_key = module.keypair.private_key_pem
  winrm_username  = var.windows_admin_username
  winrm_password  = var.windows_admin_password
}

module "network" {
  source = "../../modules/network"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  vnet_cidr             = var.vnet_cidr
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
}

module "ansible_control" {
  source = "../../modules/ansible-control"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  subnet_id      = module.network.management_subnet_id
  size           = var.vm_size
  ssh_public_key = module.keypair.public_key_openssh
  identity_id    = module.identity.control_identity_id

  identity_client_id       = module.identity.control_client_id
  subscription_id          = data.azurerm_client_config.current.subscription_id
  inventory_resource_group = azurerm_resource_group.this.name
  key_vault_name           = module.secrets.key_vault_name
  secret_name              = module.secrets.secret_name
  estate                   = module.naming.environment
  control_repo_url         = var.control_repo_url
  control_repo_branch      = var.control_repo_branch

  # Role assignments first, so they have propagated by the time cloud-init
  # makes its first Key Vault or ARM call. The NAT association must exist
  # before boot or the first apt-get has no route out.
  depends_on = [module.secrets, module.identity, module.network]
}

module "linux_workloads" {
  source = "../../modules/compute-linux"

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  subnet_id      = module.network.private_app_subnet_id
  ssh_public_key = module.keypair.public_key_openssh
  default_size   = var.vm_size

  hosts = var.linux_hosts

  depends_on = [module.network]
}

module "windows_workloads" {
  source = "../../modules/compute-windows"

  base_name            = module.naming.base_name
  suffix               = module.naming.suffix
  computer_name_prefix = module.naming.computer_name_prefix
  location             = azurerm_resource_group.this.location
  resource_group_name  = azurerm_resource_group.this.name
  tags                 = module.naming.tags

  subnet_id    = module.network.private_app_subnet_id
  subnet_cidr  = module.network.subnet_cidrs["private-app"]
  default_size = var.vm_size

  admin_username = var.windows_admin_username
  admin_password = var.windows_admin_password

  hosts = var.windows_hosts

  depends_on = [module.network]
}

module "bastion" {
  source = "../../modules/bastion"
  count  = var.create_linux_bastion ? 1 : 0

  base_name           = module.naming.base_name
  suffix              = module.naming.suffix
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = module.naming.tags

  subnet_id             = module.network.public_subnet_id
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
  ssh_public_key        = module.keypair.public_key_openssh
  size                  = var.vm_size

  depends_on = [module.network]
}

module "bastion_windows" {
  source = "../../modules/bastion-windows"
  count  = var.create_windows_bastion ? 1 : 0

  base_name            = module.naming.base_name
  suffix               = module.naming.suffix
  computer_name_prefix = module.naming.computer_name_prefix
  location             = azurerm_resource_group.this.location
  resource_group_name  = azurerm_resource_group.this.name
  tags                 = module.naming.tags

  subnet_id             = module.network.public_subnet_id
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
  admin_username        = var.windows_admin_username
  admin_password        = var.windows_admin_password
  size                  = var.vm_size

  depends_on = [module.network]
}
