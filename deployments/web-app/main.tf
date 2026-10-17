# deployments/web-app: the three-tier Service Desk. 6 VMs, as on AWS:
# 4 x Ubuntu 24.04 (web, middleware, db, client), the Linux SSH bastion and the
# Ansible control node. The db host runs Oracle MySQL (Ansible ubuntu-mysql),
# which is why the MariaDB-only ZMS microservices do not deploy here.

locals {
  linux_hosts = {
    web        = { distro = "ubuntu", role = "web" }
    middleware = { distro = "ubuntu", role = "middleware" }
    db         = { distro = "ubuntu", role = "db" }
    client     = { distro = "ubuntu", role = "client" }
  }
}

module "estate" {
  source = "../../modules/estate"

  location    = var.location
  prefix      = var.name_prefix
  environment = var.environment
  project     = var.project
  owner       = var.owner
  cost_center = var.cost_center
  tags        = var.tags

  vnet_cidr             = var.vnet_cidr
  bastion_allowed_cidrs = var.bastion_allowed_cidrs
  vm_size               = var.vm_size
  vm_sizes              = var.vm_sizes
  availability_zones    = var.availability_zones
  vm_zones              = var.vm_zones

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

  linux_hosts            = local.linux_hosts
  create_linux_bastion   = contains(["linux", "both"], var.bastion_type)
  create_windows_bastion = contains(["windows", "both"], var.bastion_type)

  private_dns_zone_name = var.private_dns_zone_name
}
