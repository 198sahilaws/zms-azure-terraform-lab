provider "azurerm" {
  # Null falls back to ARM_SUBSCRIPTION_ID, then the az CLI default.
  subscription_id = var.subscription_id

  # azurerm 5.x registers no resource providers by default.
  resource_providers_to_register = var.resource_providers_to_register

  features {
    key_vault {
      purge_soft_delete_on_destroy          = true
      purge_soft_deleted_secrets_on_destroy = true
      recover_soft_deleted_key_vaults       = true
    }
  }
}
