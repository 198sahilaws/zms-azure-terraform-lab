# One Key Vault per estate holding one secret: a JSON document with ten keys.
# Replaces the AWS Secrets Manager secret. The consolidated-document pattern
# and the "look up one field at a time" convention in Ansible carry over as is.
#
# Vault settings that matter for a lab that is torn down and rebuilt:
#   - purge_protection_enabled = false. With it on, the vault cannot be purged
#     for the retention period and the name cannot be reused. It cannot be
#     turned off once on.
#   - soft_delete_retention_days = 7, the minimum. Soft delete itself is
#     always on in Azure.
#   - The provider's key_vault features default to purging on destroy, so a
#     destroy/apply cycle works without manual `az keyvault purge`.

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "this" {
  name                = var.key_vault_name
  location            = var.location
  resource_group_name = var.resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  rbac_authorization_enabled = true
  purge_protection_enabled   = false
  soft_delete_retention_days = var.soft_delete_retention_days

  # Not needed: WinRM is bootstrapped by Run Command with a self-signed
  # certificate, not by a Key Vault certificate pushed to the VM.
  enabled_for_deployment          = false
  enabled_for_disk_encryption     = false
  enabled_for_template_deployment = false

  # The control node reaches the vault through the NAT Gateway's public IP.
  public_network_access_enabled = true

  tags = var.tags
}

resource "azurerm_role_assignment" "deployer_secrets_officer" {
  count = var.grant_deployer_access ? 1 : 0

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
  description          = "Terraform deployer writes the Ansible credentials secret"
}

resource "time_sleep" "rbac_propagation" {
  count = var.grant_deployer_access ? 1 : 0

  create_duration = var.rbac_propagation_wait

  depends_on = [azurerm_role_assignment.deployer_secrets_officer]
}

locals {
  # Exactly these ten keys. Every key has an Ansible consumer; keep this list
  # and the Ansible lookups in step.
  ansible_credentials = {
    ssh_private_key         = var.ssh_private_key
    winrm_username          = var.winrm_username
    winrm_password          = var.winrm_password
    dsrm_password           = var.dsrm_password
    domain_join_username    = var.domain_join_username
    domain_join_password    = var.domain_join_password
    mysql_root_password     = var.mysql_root_password
    servicedesk_db_password = var.servicedesk_db_password
    samba_password          = var.samba_password
    zms_app_db_password     = var.zms_app_db_password
  }

  # Plain list for the secret_keys output: keys() over the map above would
  # inherit the sensitivity of its values.
  ansible_credential_keys = [
    "domain_join_password",
    "domain_join_username",
    "dsrm_password",
    "mysql_root_password",
    "samba_password",
    "servicedesk_db_password",
    "ssh_private_key",
    "winrm_password",
    "winrm_username",
    "zms_app_db_password",
  ]
}

resource "azurerm_key_vault_secret" "ansible_credentials" {
  count = var.populate_ansible_secret ? 1 : 0

  name         = var.secret_name
  value        = jsonencode(local.ansible_credentials)
  key_vault_id = azurerm_key_vault.this.id
  content_type = "application/json"
  tags         = var.tags

  # Also orders destroy: the secret is deleted (and purged) while the deployer
  # still holds Secrets Officer.
  depends_on = [time_sleep.rbac_propagation]
}

# Replaces the AWS inline secrets-read policy. Scoped to the vault, which
# holds nothing but this one secret.
resource "azurerm_role_assignment" "reader_secrets_user" {
  count = var.attach_secrets_policy ? 1 : 0

  scope                            = azurerm_key_vault.this.id
  role_definition_name             = "Key Vault Secrets User"
  principal_id                     = var.reader_principal_id
  principal_type                   = "ServicePrincipal"
  skip_service_principal_aad_check = true
  description                      = "Ansible control node reads the credentials secret"

  lifecycle {
    precondition {
      condition     = var.reader_principal_id != ""
      error_message = "attach_secrets_policy is true but reader_principal_id is empty. Pass identity.control_principal_id, or set attach_secrets_policy = false."
    }
  }
}
