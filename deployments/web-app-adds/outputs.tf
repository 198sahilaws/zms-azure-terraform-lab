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
