# Replaces the AWS `deployment` module (shared instance profile) and the IAM
# role inside `ansible-control`.
#
# User-assigned rather than system-assigned identities: they exist before any
# VM boots, so role assignments have time to propagate before cloud-init on
# the control node makes its first Key Vault or ARM call. The Key Vault grant
# itself lives in the `secrets` module, next to the vault it scopes to.

resource "azurerm_user_assigned_identity" "control" {
  count = var.create_control_identity ? 1 : 0

  name                = "${var.base_name}-id-ansible-control-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# Replaces the inline ec2-inventory-read policy (DescribeInstances etc.).
# Reader on the resource group is what azure_rm needs to enumerate VMs, NICs
# and their tags, and it also bounds the inventory to this estate.
resource "azurerm_role_assignment" "control_inventory_reader" {
  count = var.create_control_identity && var.assign_inventory_reader ? 1 : 0

  scope                            = var.resource_group_id
  role_definition_name             = "Reader"
  principal_id                     = azurerm_user_assigned_identity.control[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
  description                      = "Ansible dynamic inventory (azure_rm) for ${var.base_name}"
}

resource "azurerm_user_assigned_identity" "workload" {
  count = var.create_workload_identity ? 1 : 0

  name                = "${var.base_name}-id-workload-${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "workload_artifact_reader" {
  count = var.create_workload_identity && var.grant_artifact_read ? 1 : 0

  scope                            = var.artifact_storage_account_id
  role_definition_name             = "Storage Blob Data Reader"
  principal_id                     = azurerm_user_assigned_identity.workload[0].principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
  description                      = "Workload artifact reads for ${var.base_name}"

  lifecycle {
    precondition {
      condition     = var.artifact_storage_account_id != ""
      error_message = "grant_artifact_read is true but artifact_storage_account_id is empty."
    }
  }
}
