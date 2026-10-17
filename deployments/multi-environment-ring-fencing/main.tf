# deployments/multi-environment-ring-fencing: 14 VMs, as on AWS. Three rings
# (prod, uat, dev) of four Ubuntu hosts (web, middleware, db, client), plus a
# shared Linux bastion and the Ansible control node.
#
# The fence is in the ring NSGs (modules/network-ringfence): a host accepts
# traffic from its own ring and from the shared bastion/control subnets, and
# nothing from other rings. Built but never applied on AWS, so there is no
# live behaviour to match, only the intent: run verify-ring-fence.sh after
# the first apply.

module "estate" {
  source = "../../modules/estate-ringfenced"

  location    = var.location
  prefix      = var.name_prefix
  environment = var.environment
  project     = var.project
  owner       = var.owner
  cost_center = var.cost_center
  tags        = var.tags

  vnet_cidr             = var.vnet_cidr
  environments          = var.environments
  tier_os               = var.tier_os
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
  blocked_egress_rings  = var.blocked_egress_rings
  private_dns_zone_name = var.private_dns_zone_name

  create_linux_bastion   = contains(["linux", "both"], var.bastion_type)
  create_windows_bastion = contains(["windows", "both"], var.bastion_type)
  vm_size                = var.vm_size
  vm_sizes               = var.vm_sizes
  availability_zones     = var.availability_zones
  vm_zones               = var.vm_zones

  control_repo_url    = var.control_repo_url
  control_repo_branch = var.control_repo_branch
  reconverge_minutes  = var.reconverge_minutes

  windows_admin_username  = var.windows_admin_username
  windows_admin_password  = var.windows_admin_password
  dsrm_password           = var.dsrm_password
  domain_join_username    = var.domain_join_username
  domain_join_password    = var.domain_join_password
  mysql_root_password     = var.mysql_root_password
  servicedesk_db_password = var.servicedesk_db_password
  samba_password          = var.samba_password
  zms_app_db_password     = var.zms_app_db_password
}
