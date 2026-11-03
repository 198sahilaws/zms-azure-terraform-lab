# deployments/web-app-adds: the three-tier Service Desk of deployments/web-app
# on a distro of your choice, plus an Active Directory forest. 8 VMs by
# default:
#   4 x Linux (web, middleware, db, client): Ubuntu, RHEL or SLES, any version
#       compute-linux supports, chosen for the whole tier set (linux_distro /
#       linux_os_version) or per tier (tier_os)
#   2 x Windows Server 2022: dc (forest root, the domain you give in
#       ad_domain_name) and rodc (read-only DC)
#   the Linux SSH bastion and the Ansible control node
#
# Subnets (default VNet 10.193.0.0/16):
#   public              .0/24   bastion
#   private-app         .10/24  web, middleware, db
#   client              .40/24  client
#   infra               .50/24  dc (.10), rodc (.12)
#   ansible-management  .60/24  Ansible control node
# plus the reserved private-eks (.20) and management (.30) tiers every estate
# has; nothing is placed in them here. Every subnet keeps the flat model
# (AllowVnetInBound) and the NAT Gateway, so every host reaches the DCs and
# the control node reaches every host.
#
# The database engine follows the db distro, exactly as the Ansible repo maps
# it: Oracle MySQL on Ubuntu (ubuntu-mysql), MariaDB on RHEL and SLES
# (rhel-mariadb, sles-mariadb). The Service Desk schema runs on either.

locals {
  tiers = ["web", "middleware", "db", "client"]

  # Version used when a distro is chosen without one: the newest Ubuntu LTS,
  # RHEL 9 (the most widely supported), and SLES 15 (SP7).
  default_os_version = {
    ubuntu = "24.04"
    rhel   = "9"
    sles   = "15"
  }

  # One distro for every tier, unless tier_os names that tier. Versions are
  # always resolved here (never left null), so every host carries an
  # OSVersion tag and lands in an osver_<version> Ansible group.
  tier_os = {
    for t in local.tiers : t => (
      contains(keys(var.tier_os), t)
      ? {
        distro     = var.tier_os[t].distro
        os_version = coalesce(var.tier_os[t].os_version, local.default_os_version[var.tier_os[t].distro])
      }
      : {
        distro     = var.linux_distro
        os_version = coalesce(var.linux_os_version, local.default_os_version[var.linux_distro])
      }
    )
  }

  linux_hosts = {
    for t, os in local.tier_os : t => {
      distro     = os.distro
      os_version = os.os_version
      role       = t
      # The client gets its own subnet; the other tiers stay in private-app.
      subnet = t == "client" ? "client" : null
    }
  }

  # Exactly one dc (windows-adds builds a forest on every role_dc host) and
  # one read-only DC. Both get static IPs from the infra subnet: dc .10 and
  # rodc .12 (modules/compute-windows dc_ip_host_numbers). The control node
  # is in its own ansible-management subnet. The RODC replicates from the dc;
  # no additional writable DC (adc) is built.
  windows_hosts = {
    dc   = { role = "dc" }
    rodc = { role = "rodc" }
  }

  # NetBIOS name: given, or the first DNS label upper-cased and cut to 15
  # characters (corp.example.com -> CORP), without a trailing hyphen.
  ad_netbios_name = (var.ad_netbios_name != "" ? var.ad_netbios_name
    : replace(upper(substr(split(".", var.ad_domain_name)[0], 0, 15)), "/-+$/", "")
  )

  # cidrsubnet(vnet_cidr, 8, offset), next to the tiers at .0, .10, .20 and
  # .30, unless client_subnet_cidr / infra_subnet_cidr /
  # ansible_management_subnet_cidr give a block.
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

  # The client, infra and ansible-management subnets. Same flat model as the tiers (each NSG
  # keeps only AllowVnetInBound) and the same NAT Gateway, so the DCs reach
  # Windows Update / Chocolatey and every tier reaches the DCs.
  extra_subnets  = local.extra_subnets
  windows_subnet = "infra"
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
  windows_hosts          = local.windows_hosts
  create_linux_bastion   = contains(["linux", "both"], var.bastion_type)
  create_windows_bastion = contains(["windows", "both"], var.bastion_type)

  # The forest. publish_ad_domain tags both DCs with ADDomain / ADNetBIOS,
  # which the Ansible AD plays read instead of their built-in alcor.co.in.
  ad_domain_name    = var.ad_domain_name
  ad_netbios_name   = local.ad_netbios_name
  publish_ad_domain = true

  # The Linux tiers keep an Azure Private DNS zone (auto-registration plus
  # web/middleware/db/client aliases). It must not be named like the forest
  # (variables.tf enforces that), or it would answer for the domain instead
  # of the domain controllers.
  private_dns_zone_name = var.private_dns_zone_name
}
