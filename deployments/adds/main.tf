# deployments/adds: the Active Directory lab. 7 VMs, as on AWS:
# 5 x Windows Server 2022 (dc, adc, rodc, client, fileshare), the Windows RDP
# bastion and the Ansible control node. The forest is ad_domain_name
# (default safemarch.local).

locals {
  # Fixed at the deployment boundary, as on AWS. Exactly one dc: windows-adds
  # creates a forest on every role_dc host. adc is the additional writable DC
  # (it must exist before rodc, which replicates from a writable DC). dc, adc
  # and rodc get static IPs .10, .11, .12 in the private-app subnet.
  windows_hosts = {
    dc     = { role = "dc" }
    adc    = { role = "adc" }
    rodc   = { role = "rodc" }
    client = { role = "client" }
    share  = { role = "fileshare" }
  }

  # NetBIOS name: given, or the first DNS label upper-cased and cut to 15
  # characters (safemarch.local -> SAFEMARCH), without a trailing hyphen.
  ad_netbios_name = (var.ad_netbios_name != "" ? var.ad_netbios_name
    : replace(upper(substr(split(".", var.ad_domain_name)[0], 0, 15)), "/-+$/", "")
  )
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

  windows_hosts          = local.windows_hosts
  create_linux_bastion   = contains(["linux", "both"], var.bastion_type)
  create_windows_bastion = contains(["windows", "both"], var.bastion_type)

  # The forest. publish_ad_domain tags every Windows VM (dc, adc, rodc,
  # client, share) with ADDomain / ADNetBIOS, which the Ansible AD plays read
  # to build the forest, promote the other DCs and join the members. Without
  # the tags they fall back to their built-in alcor.co.in.
  ad_domain_name    = var.ad_domain_name
  ad_netbios_name   = local.ad_netbios_name
  publish_ad_domain = true

  # No Azure Private DNS zone: the domain controllers are authoritative for
  # ad_domain_name, and a private zone of the same name would shadow them.
  private_dns_zone_name = ""
}
