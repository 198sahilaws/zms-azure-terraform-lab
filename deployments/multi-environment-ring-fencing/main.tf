# deployments/multi-environment-ring-fencing: 14 VMs, as on AWS. Three rings
# (prod, uat, dev) of four Ubuntu hosts (web, middleware, db, client), plus a
# shared Linux bastion and the Ansible control node.
#
# No network fence: every ring NSG admits the whole VNet (Azure's default
# AllowVnetInBound), so the rings, the bastion and the control node all reach
# each other on every port. Separating the rings is left to host-level policy
# (ZMS microsegmentation). verify-ring-fence.sh checks that baseline: every
# ring host reachable from everywhere.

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

  encryption_at_host_enabled = var.encryption_at_host_enabled
  trusted_launch             = var.trusted_launch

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
}
