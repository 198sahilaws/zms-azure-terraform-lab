output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "key_vault_name" {
  value = module.secrets.key_vault_name
}

output "secret_name" {
  value = module.secrets.secret_name
}

output "secret_keys" {
  value = module.secrets.secret_keys
}

output "control_identity_client_id" {
  value = module.identity.control_client_id
}

output "control_principal_id" {
  value = module.identity.control_principal_id
}

output "private_key_path" {
  value = module.keypair.private_key_path
}

output "verify_secret_keys" {
  description = "PowerShell: lists the JSON keys in the secret without printing any values."
  value       = "(az keyvault secret show --vault-name ${module.secrets.key_vault_name} --name ${module.secrets.secret_name} --query value -o tsv | ConvertFrom-Json).PSObject.Properties.Name"
}

output "vnet_name" {
  value = module.network.vnet_name
}

output "subnet_cidrs" {
  value = module.network.subnet_cidrs
}

output "nat_public_ip" {
  value = module.network.nat_public_ip
}

output "verify_subnets" {
  description = "Per subnet: CIDR, default outbound access (expect False), NAT Gateway and NSG attached (expect both set)."
  value       = "az network vnet subnet list -g ${azurerm_resource_group.this.name} --vnet-name ${module.network.vnet_name} --query \"[].{name:name, prefix:addressPrefix, defaultOutbound:defaultOutboundAccess, natGateway:natGateway.id, nsg:networkSecurityGroup.id}\" -o jsonc"
}

output "control_node_private_ip" {
  value = module.ansible_control.private_ip
}

output "linux_hosts" {
  value = module.linux_workloads.hosts
}

output "verify_vms" {
  description = "Per VM: size, encryption at host (expect true), Trusted Launch, and the contract tags."
  value       = "az vm list -g ${azurerm_resource_group.this.name} --query \"[].{name:name, size:hardwareProfile.vmSize, encAtHost:securityProfile.encryptionAtHost, security:securityProfile.securityType, role:tags.Role, os:tags.OS, distro:tags.Distro}\" -o table"
}

output "windows_hosts" {
  value = module.windows_workloads.hosts
}

output "bastion_ssh" {
  description = "SSH to the Linux bastion with the estate key."
  value       = try("ssh -i ${module.keypair.private_key_path} ${module.bastion[0].admin_username}@${module.bastion[0].public_ip}", null)
}

output "windows_bastion_public_ip" {
  value = one(module.bastion_windows[*].public_ip)
}

output "verify_winrm_bootstrap" {
  description = "PowerShell: Run Command state and exit code per Windows host (expect Succeeded / 0)."
  value       = length(var.windows_hosts) == 0 ? null : join("; ", [for k, name in module.windows_workloads.vm_names : "az vm run-command show -g ${azurerm_resource_group.this.name} --vm-name ${name} --run-command-name winrm-bootstrap --instance-view --query \"{vm:'${name}', state:instanceView.executionState, exit:instanceView.exitCode}\" -o tsv"])
}

output "verify_control_node" {
  description = "Runs scripts/verify-control-node.sh on the control node (from this directory)."
  value       = "az vm run-command invoke -g ${azurerm_resource_group.this.name} -n ${module.ansible_control.vm_name} --command-id RunShellScript --scripts '@scripts/verify-control-node.sh' --query \"value[0].message\" -o tsv"
}

output "verify_role_assignments" {
  description = "Lists the control identity's role assignments (expect Reader on the resource group and Key Vault Secrets User on the vault)."
  value       = "az role assignment list --assignee ${module.identity.control_principal_id} --all --query \"[].{role:roleDefinitionName, scope:scope}\" -o table"
}
