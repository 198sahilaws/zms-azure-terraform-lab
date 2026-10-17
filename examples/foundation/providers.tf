provider "azurerm" {
  # Null falls back to ARM_SUBSCRIPTION_ID, then the az CLI default subscription.
  subscription_id = var.subscription_id

  # azurerm 5.x registers no resource providers by default. Register only what
  # this estate uses; needs permission to register providers on the subscription.
  resource_providers_to_register = var.resource_providers_to_register

  features {
    key_vault {
      # Provider defaults, stated explicitly because the destroy/rebuild cycle
      # depends on them.
      purge_soft_delete_on_destroy          = true
      purge_soft_deleted_secrets_on_destroy = true
      recover_soft_deleted_key_vaults       = true
    }
  }
}
