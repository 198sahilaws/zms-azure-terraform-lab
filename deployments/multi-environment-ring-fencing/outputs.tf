output "resource_group_name" {
  value = module.estate.resource_group_name
}

output "ring_cidrs" {
  value = module.estate.ring_cidrs
}

output "subnet_cidrs" {
  value = module.estate.subnet_cidrs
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

output "ring_hosts" {
  value = module.estate.ring_hosts
}

output "bastion_public_ip" {
  value = module.estate.bastion_public_ip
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
  value = "az vm list -g ${module.estate.resource_group_name} --query \"[].{name:name, encAtHost:securityProfile.encryptionAtHost, role:tags.Role, appenv:tags.AppEnv, distro:tags.Distro}\" -o table"
}

output "verify_control_node" {
  description = "Runs scripts/verify-control-node.sh on the control node (run from this directory)."
  value       = module.estate.control_node == null ? null : "az vm run-command invoke -g ${module.estate.resource_group_name} -n ${module.estate.control_node.name} --command-id RunShellScript --scripts '@../../scripts/verify-control-node.sh' --query \"value[0].message\" -o tsv"
}

output "verify_ring_fence" {
  description = "Runs verify-ring-fence.sh from the control node (expect all OPEN) and from the first host of every ring (expect own ring OPEN, others BLOCKED)."
  value = join("; ", concat(
    module.estate.control_node == null ? [] : ["az vm run-command invoke -g ${module.estate.resource_group_name} -n ${module.estate.control_node.name} --command-id RunShellScript --scripts '@verify-ring-fence.sh' --query \"value[0].message\" -o tsv"],
    [for env in var.environments : "az vm run-command invoke -g ${module.estate.resource_group_name} -n ${module.estate.ring_vm_names["${env}-web"]} --command-id RunShellScript --scripts '@verify-ring-fence.sh' --query \"value[0].message\" -o tsv"]
  ))
}

output "instances" {
  description = "Every VM with its resolved size and zone. Check it in terraform plan before applying a size or zone change."
  value       = module.estate.instances
}

output "windows_bastion_public_ip" {
  value = module.estate.windows_bastion_public_ip
}
