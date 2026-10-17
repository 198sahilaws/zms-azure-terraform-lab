# deployments/custom: an unopinionated passthrough of every estate input,
# reproducing the pre-split behaviour of the AWS repo. Defaults: 2 Ubuntu and
# 2 Windows workloads, the Linux bastion and the control node (6 VMs; AWS had 8
# before Amazon Linux was removed). Use it for one-off layouts, e.g. the ZMS
# microservices host set (see terraform.tfvars.example).

module "estate" {
  source = "../../modules/estate"

  location    = var.location
  prefix      = var.prefix
  environment = var.environment
  owner       = var.owner
  cost_center = var.cost_center
  tags        = var.tags

  vnet_cidr             = var.vnet_cidr
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
  vm_size               = var.vm_size

  control_repo_url    = var.control_repo_url
  control_repo_branch = var.control_repo_branch
  alert_webhook_url   = var.alert_webhook_url

  windows_admin_username  = var.windows_admin_username
  windows_admin_password  = var.windows_admin_password
  dsrm_password           = var.dsrm_password
  domain_join_username    = var.domain_join_username
  domain_join_password    = var.domain_join_password
  mysql_root_password     = var.mysql_root_password
  servicedesk_db_password = var.servicedesk_db_password
  samba_password          = var.samba_password
  zms_app_db_password     = var.zms_app_db_password

  linux_hosts            = var.linux_hosts
  windows_hosts          = var.windows_hosts
  create_linux_bastion   = var.create_linux_bastion
  create_windows_bastion = var.create_windows_bastion
  enable_ansible_control = var.enable_ansible_control

  private_dns_zone_name = var.private_dns_zone_name
  dns_host_aliases      = var.dns_host_aliases
  dns_servers           = var.dns_servers

  subnet_newbits            = var.subnet_newbits
  create_private_eks_subnet = var.create_private_eks_subnet
  nat_gateway_sku           = var.nat_gateway_sku

  os_disk_storage_account_type = var.os_disk_storage_account_type
  encryption_at_host_enabled   = var.encryption_at_host_enabled
  trusted_launch               = var.trusted_launch
  windows_patch_mode           = var.windows_patch_mode

  populate_ansible_secret  = var.populate_ansible_secret
  write_connection_details = var.write_connection_details
}
