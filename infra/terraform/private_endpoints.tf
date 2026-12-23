resource "azurerm_private_endpoint" "storage" {
  name                = "pep-cdebite-storage"
  resource_group_name = azurerm_resource_group.data_platform.name
  location            = azurerm_resource_group.data_platform.location
  subnet_id           = module.network.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-cdebite-storage"
    private_connection_resource_id = module.storage.storage_account_id
    subresource_names              = ["dfs"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "pdzg-cdebite-storage"
    private_dns_zone_ids = [module.network.private_dns_zone_ids["privatelink.dfs.core.windows.net"]]
  }
}

resource "azurerm_private_endpoint" "storage_blob" {
  count = var.create_blob_private_endpoint ? 1 : 0

  name                = "pep-cdebite-storage-blob"
  resource_group_name = azurerm_resource_group.data_platform.name
  location            = azurerm_resource_group.data_platform.location
  subnet_id           = module.network.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-cdebite-storage-blob"
    private_connection_resource_id = module.storage.storage_account_id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "pdzg-cdebite-storage-blob"
    private_dns_zone_ids = [module.network.private_dns_zone_ids["privatelink.blob.core.windows.net"]]
  }
}

resource "azurerm_private_endpoint" "key_vault" {
  name                = "pep-cdebite-key-vault"
  resource_group_name = azurerm_resource_group.data_platform.name
  location            = azurerm_resource_group.data_platform.location
  subnet_id           = module.network.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-cdebite-key-vault"
    private_connection_resource_id = azurerm_key_vault.cdebite.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "pdzg-cdebite-key-vault"
    private_dns_zone_ids = [module.network.private_dns_zone_ids["privatelink.vaultcore.azure.net"]]
  }
}

resource "azurerm_private_endpoint" "databricks" {
  name                = "pep-cdebite-databricks"
  resource_group_name = azurerm_resource_group.data_platform.name
  location            = azurerm_resource_group.data_platform.location
  subnet_id           = module.network.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-cdebite-databricks"
    private_connection_resource_id = module.databricks.workspace_id
    subresource_names              = ["databricks_ui_api"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "pdzg-cdebite-databricks"
    private_dns_zone_ids = [module.network.private_dns_zone_ids["privatelink.azuredatabricks.net"]]
  }
}
