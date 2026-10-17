output "control_identity_id" {
  description = "Resource ID of the control node identity, for the VM's identity block. Null if not created."
  value       = one(azurerm_user_assigned_identity.control[*].id)
}

output "control_principal_id" {
  description = "Object (principal) ID of the control node identity, for role assignments. Null if not created."
  value       = one(azurerm_user_assigned_identity.control[*].principal_id)
}

output "control_client_id" {
  description = "Client ID of the control node identity. Written to estate.env as AZURE_CLIENT_ID for azure.azcollection managed-identity auth. Null if not created."
  value       = one(azurerm_user_assigned_identity.control[*].client_id)
}

output "workload_identity_id" {
  description = "Resource ID of the shared workload identity. Null if not created."
  value       = one(azurerm_user_assigned_identity.workload[*].id)
}

output "workload_principal_id" {
  description = "Object (principal) ID of the shared workload identity. Null if not created."
  value       = one(azurerm_user_assigned_identity.workload[*].principal_id)
}

output "workload_client_id" {
  description = "Client ID of the shared workload identity. Null if not created."
  value       = one(azurerm_user_assigned_identity.workload[*].client_id)
}
