# deployments/web-app: the three-tier Service Desk. 6 VMs, as on AWS:
# 4 x Ubuntu 24.04 (web, middleware, db, client), the Linux SSH bastion and the
# Ansible control node. The db host runs Oracle MySQL (Ansible ubuntu-mysql),
# which is why the MariaDB-only ZMS microservices do not deploy here.
#
# Subnets (default VNet 10.191.0.0/16):
#   public              .0/24   bastion
#   private-app         .10/24  web, middleware, db
#   client              .40/24  client
#   infra               .50/24  infrastructure services (nothing placed yet)
#   ansible-management  .60/24  Ansible control node
# plus the reserved private-eks (.20) and management (.30) tiers every estate
# has; nothing is placed in them here. Every subnet keeps the flat model
# (AllowVnetInBound) and the NAT Gateway, so the client still reaches the web
# tier and the control node still reaches every host.

locals {
  linux_hosts = {
    web        = { distro = "ubuntu", role = "web" }
    middleware = { distro = "ubuntu", role = "middleware" }
    db         = { distro = "ubuntu", role = "db" }
    client     = { distro = "ubuntu", role = "client", subnet = "client" }
  }

  # cidrsubnet(vnet_cidr, 8, offset) unless a CIDR is given.
  extra_subnets = {
    client = {
      offset = var.client_subnet_cidr == null ? 40 : null
      cidr   = var.client_subnet_cidr
    }
    infra = {
      offset = var.infra_subnet_cidr == null ? 50 : null
      cidr   = var.infra_subnet_cidr
    }
    "ansible-management" = {
      offset = var.ansible_management_subnet_cidr == null ? 60 : null
      cidr   = var.ansible_management_subnet_cidr
    }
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

  encryption_at_host_enabled = var.encryption_at_host_enabled
  trusted_launch             = var.trusted_launch

  extra_subnets  = local.extra_subnets
  control_subnet = "ansible-management"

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

  linux_hosts            = local.linux_hosts
  create_linux_bastion   = contains(["linux", "both"], var.bastion_type)
  create_windows_bastion = contains(["windows", "both"], var.bastion_type)

  private_dns_zone_name = var.private_dns_zone_name
}
