module "databricks" {
  source = "./modules/databricks"

  workspace_name                    = var.databricks_workspace_name
  resource_group_name               = azurerm_resource_group.data_platform.name
  location                          = azurerm_resource_group.data_platform.location
  managed_resource_group_name       = var.databricks_managed_resource_group_name
  access_connector_name             = var.databricks_access_connector_name
  virtual_network_id                = module.network.virtual_network_id
  public_subnet_name                = module.network.databricks_public_subnet_name
  private_subnet_name               = module.network.databricks_private_subnet_name
  public_subnet_nsg_association_id  = module.network.databricks_public_nsg_association_id
  private_subnet_nsg_association_id = module.network.databricks_private_nsg_association_id
  public_network_access_enabled     = true
  infrastructure_encryption_enabled = true
  tags                              = var.tags
}
