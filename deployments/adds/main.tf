# deployments/adds: the Active Directory lab. 7 VMs, as on AWS:
# 5 x Windows Server 2022 (dc, adc, rodc, client, fileshare), the Windows RDP
# bastion and the Ansible control node.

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
}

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

  windows_hosts          = local.windows_hosts
  create_linux_bastion   = false
  create_windows_bastion = true

  # No Azure Private DNS zone: the domain controllers are authoritative for
  # alcor.co.in, and a private zone of the same name would shadow them.
  private_dns_zone_name = ""
}
