output "resource_group_name" {
  value = module.estate.resource_group_name
}

output "key_vault_name" {
  value = module.estate.key_vault_name
}

output "secret_name" {
  value = module.estate.secret_name
}

output "nat_public_ip" {
  value = module.estate.nat_public_ip
}

output "control_node" {
  value = module.estate.control_node
}

output "linux_hosts" {
  value = module.estate.linux_hosts
}

output "windows_hosts" {
  value = module.estate.windows_hosts
}

output "bastion_public_ip" {
  value = module.estate.bastion_public_ip
}

output "windows_bastion_public_ip" {
  value = module.estate.windows_bastion_public_ip
}

output "private_dns_zone_name" {
  value = module.estate.private_dns_zone_name
}

output "private_key_path" {
  value = module.estate.private_key_path
}

output "connection_details" {
  description = "Also written to connection-details.txt here."
  value       = module.estate.connection_details
}

output "verify_vms" {
  description = "Per VM: size, encryption at host, security type and contract tags."
  value       = "az vm list -g ${module.estate.resource_group_name} --query \"[].{name:name, size:hardwareProfile.vmSize, encAtHost:securityProfile.encryptionAtHost, security:securityProfile.securityType, os:tags.OS, distro:tags.Distro, role:tags.Role}\" -o table"
}

output "verify_control_node" {
  description = "Runs scripts/verify-control-node.sh on the control node (run from this directory)."
  value       = module.estate.control_node == null ? null : "az vm run-command invoke -g ${module.estate.resource_group_name} -n ${module.estate.control_node.name} --command-id RunShellScript --scripts '@../../scripts/verify-control-node.sh' --query \"value[0].message\" -o tsv"
}

output "verify_winrm_bootstrap" {
  description = "Run Command state and exit code per Windows host (expect Succeeded / 0)."
  value       = length(module.estate.windows_vm_names) == 0 ? null : join("; ", [for k, name in module.estate.windows_vm_names : "az vm run-command show -g ${module.estate.resource_group_name} --vm-name ${name} --run-command-name winrm-bootstrap --instance-view --query \"{vm:'${name}', state:instanceView.executionState, exit:instanceView.exitCode}\" -o tsv"])
}

output "instances" {
  description = "Every VM with its resolved size and zone. Check it in terraform plan before applying a size or zone change."
  value       = module.estate.instances
}

# ---------------------------------------------------------------------------
# What this deployment adds to web-app
# ---------------------------------------------------------------------------

output "linux_os" {
  description = "Distro and version per Linux tier, as resolved from linux_distro, linux_os_version and tier_os."
  value       = local.tier_os
}

output "subnet_cidrs" {
  description = "Every subnet by name, including client, infra (domain controllers) and ansible-management (control node)."
  value       = module.estate.subnet_cidrs
}

output "ad_domain" {
  description = "The forest Ansible builds (ADDomain / ADNetBIOS tags on both DCs)."
  value = {
    dns_name     = var.ad_domain_name
    netbios_name = local.ad_netbios_name
  }
}

output "domain_controllers" {
  description = "dc (forest root) and rodc: computer name and static IP. Point a host's DNS at the dc to join the domain."
  value = {
    for k, h in module.estate.windows_hosts : k => {
      computer_name = h.computer_name
      private_ip    = h.private_ip
      read_only     = h.role == "rodc"
    }
  }
}

output "verify_ad" {
  description = "Lists the domain controllers as AD sees them, via Run Command on the dc (expect two, the rodc with IsReadOnly True). Run after Ansible has promoted both, about 30-45 minutes after apply."
  value       = "az vm run-command invoke -g ${module.estate.resource_group_name} -n ${module.estate.windows_vm_names["dc"]} --command-id RunPowerShellScript --scripts \"Get-ADDomainController -Filter * | Format-Table Name,IPv4Address,IsReadOnly,Site -AutoSize | Out-String -Width 200\" --query \"value[0].message\" -o tsv"
}

# ---------------------------------------------------------------------------
# Quick reference. Every value is defined once in local.quick_reference and
# exposed two ways:
#   terraform output quick_reference         all of them, nothing else
#   terraform output -raw web_private_ip     one value, for scripts
# ---------------------------------------------------------------------------

locals {
  quick_reference = {
    control_node_private_ip = try(module.estate.control_node.private_ip, null)

    # The four tier keys always exist: local.tiers fixes them, whatever
    # linux_distro / tier_os choose, so direct indexing cannot fail.
    web_private_ip        = module.estate.linux_hosts["web"].private_ip
    middleware_private_ip = module.estate.linux_hosts["middleware"].private_ip
    db_private_ip         = module.estate.linux_hosts["db"].private_ip
    client_private_ip     = module.estate.linux_hosts["client"].private_ip

    # Whichever bastion bastion_type builds: the Linux one for linux or both,
    # the Windows one for windows. The estate's bastion_* outputs are
    # Linux-only (null for bastion_type = "windows"), so fall back to the
    # windows_bastion_* pair. coalesce() errors when every argument is null
    # (bastion_type = "none"); try() turns that into null.
    bastion_private_ip = try(coalesce(module.estate.bastion_private_ip, module.estate.windows_bastion_private_ip), null)
    bastion_public_ip  = try(coalesce(module.estate.bastion_public_ip, module.estate.windows_bastion_public_ip), null)

    location              = module.estate.location
    bastion_allowed_cidrs = var.bastion_allowed_cidrs
    vnet_name             = module.estate.vnet_name
    # The VNet's resource GUID, which the portal calls "VNet ID" (resourceGuid in
    # az network vnet show), not the ARM resource ID; that is vnet_resource_id.
    vnet_id = module.estate.vnet_guid

    # The estate exports subnet IDs, not names. An Azure resource ID ends in
    # .../subnets/<name>, so the last path segment is the name Azure shows.
    client_subnet_name = reverse(split("/", module.estate.subnet_ids["client"]))[0]

    key_vault_name        = module.estate.key_vault_name
    ad_netbios_name_input = var.ad_netbios_name

    # abspath() returns forward slashes on Windows too, so basename() works
    # on every OS.
    private_key_file_name = module.estate.private_key_path == null ? null : basename(module.estate.private_key_path)
  }
}

output "quick_reference" {
  description = "The 14 lab quick-reference values in one object (Terraform prints the keys alphabetically)."
  value       = local.quick_reference
}

output "control_node_private_ip" {
  description = "Private IP of the Ansible control node (ansible-management subnet), or null when the estate has no control node."
  value       = local.quick_reference.control_node_private_ip
}

output "web_private_ip" {
  description = "Private IP of the web server (private-app subnet)."
  value       = local.quick_reference.web_private_ip
}

output "middleware_private_ip" {
  description = "Private IP of the middleware server (private-app subnet)."
  value       = local.quick_reference.middleware_private_ip
}

output "db_private_ip" {
  description = "Private IP of the database server (private-app subnet)."
  value       = local.quick_reference.db_private_ip
}

output "client_private_ip" {
  description = "Private IP of the client (client subnet)."
  value       = local.quick_reference.client_private_ip
}

output "bastion_private_ip" {
  description = "Private IP of the bastion bastion_type builds (Linux for linux or both, Windows for windows), or null when bastion_type is none."
  value       = local.quick_reference.bastion_private_ip
}

output "windows_bastion_private_ip" {
  description = "Private IP of the Windows RDP bastion (public subnet), or null when bastion_type is linux or none."
  value       = module.estate.windows_bastion_private_ip
}

output "location" {
  description = "Azure region everything was deployed to, as Azure reports it on the resource group."
  value       = local.quick_reference.location
}

output "bastion_allowed_cidrs" {
  description = "Source CIDRs allowed to reach the bastions, exactly as given in bastion_allowed_cidrs."
  value       = local.quick_reference.bastion_allowed_cidrs
}

output "vnet_name" {
  description = "Name of the virtual network."
  value       = local.quick_reference.vnet_name
}

output "vnet_id" {
  description = "Resource GUID of the virtual network (the portal's VNet ID)."
  value       = local.quick_reference.vnet_id
}

output "vnet_resource_id" {
  description = "ARM resource ID of the virtual network (/subscriptions/.../virtualNetworks/<name>), for az CLI --ids and other Terraform references. Not part of quick_reference."
  value       = module.estate.vnet_id
}

output "client_subnet_name" {
  description = "Azure name of the subnet the client is deployed in."
  value       = local.quick_reference.client_subnet_name
}

output "ad_netbios_name_input" {
  description = "ad_netbios_name exactly as given (empty means it was left to default). The NetBIOS name actually used, given or derived, is ad_domain.netbios_name."
  value       = local.quick_reference.ad_netbios_name_input
}

output "private_key_file_name" {
  description = "File name of the SSH private key Terraform wrote for the operator (full path in private_key_path), or null when no key file is written."
  value       = local.quick_reference.private_key_file_name
}
