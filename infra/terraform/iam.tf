data "azurerm_resource_group" "shared" {
  name = var.shared_resource_group_name
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "cdebite" {
  name                          = var.key_vault_name
  location                      = data.azurerm_resource_group.shared.location
  resource_group_name           = data.azurerm_resource_group.shared.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  soft_delete_retention_days    = 90
  purge_protection_enabled      = false
  rbac_authorization_enabled    = true
  public_network_access_enabled = false
  tags                          = var.tags

  network_acls {
    bypass         = "AzureServices"
    default_action = "Deny"
  }
}

resource "azurerm_role_assignment" "storage_blob_data_contributor" {
  scope                = module.storage.storage_account_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.runtime_principal_object_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "databricks_storage_blob_data_contributor" {
  scope                = module.storage.storage_account_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.databricks.access_connector_principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "compute_storage_blob_data_contributor" {
  scope                = module.storage.storage_account_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.compute.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "compute_key_vault_secrets_user" {
  scope                = azurerm_key_vault.cdebite.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.compute.principal_id
  principal_type       = "ServicePrincipal"
}
