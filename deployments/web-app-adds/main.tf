# deployments/web-app-adds: the three-tier Service Desk of deployments/web-app
# on a distro of your choice, plus an Active Directory forest in its own
# subnet. 8 VMs by default:
#   4 x Linux (web, middleware, db, client): Ubuntu, RHEL or SLES, any version
#       compute-linux supports, chosen for the whole tier set (linux_distro /
#       linux_os_version) or per tier (tier_os)
#   2 x Windows Server 2022 in the identity subnet: dc (forest root, the
#       domain you give in ad_domain_name) and rodc (read-only DC)
#   the Linux SSH bastion and the Ansible control node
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
    }
  }

  # Exactly one dc (windows-adds builds a forest on every role_dc host) and
  # one read-only DC. Both get static IPs from the identity subnet:
  # dc .10 and rodc .12 (modules/compute-windows dc_ip_host_numbers). The
  # RODC replicates from the dc; no additional writable DC (adc) is built.
  windows_hosts = {
    dc   = { role = "dc" }
    rodc = { role = "rodc" }
  }

  # NetBIOS name: given, or the first DNS label upper-cased and cut to 15
  # characters (corp.example.com -> CORP), without a trailing hyphen.
  ad_netbios_name = (var.ad_netbios_name != "" ? var.ad_netbios_name
    : replace(upper(substr(split(".", var.ad_domain_name)[0], 0, 15)), "/-+$/", "")
  )

  # cidrsubnet(vnet_cidr, 8, 40): 10.193.40.0/24 with the default VNet, next
  # to the tiers at .0, .10, .20 and .30. identity_subnet_cidr overrides it.
  identity_subnet = {
    offset = var.identity_subnet_cidr == null ? 40 : null
    cidr   = var.identity_subnet_cidr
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

  # The new subnet. Same flat model as the tiers (its NSG keeps only
  # AllowVnetInBound) and the same NAT Gateway, so the DCs reach Windows
  # Update / Chocolatey and every tier reaches the DCs.
  extra_subnets  = { identity = local.identity_subnet }
  windows_subnet = "identity"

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
