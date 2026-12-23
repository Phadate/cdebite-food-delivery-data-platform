module "network" {
  source = "./modules/network"

  resource_group_name                      = azurerm_resource_group.data_platform.name
  location                                 = azurerm_resource_group.data_platform.location
  vnet_name                                = var.vnet_name
  vnet_address_space                       = var.vnet_address_space
  databricks_nsg_name                      = var.databricks_nsg_name
  private_endpoint_subnet_name             = var.private_endpoint_subnet_name
  private_endpoint_subnet_address_prefix   = var.private_endpoint_subnet_address_prefix
  compute_subnet_name                      = var.compute_subnet_name
  compute_subnet_address_prefix            = var.compute_subnet_address_prefix
  databricks_public_subnet_name            = var.databricks_public_subnet_name
  databricks_public_subnet_address_prefix  = var.databricks_public_subnet_address_prefix
  databricks_private_subnet_name           = var.databricks_private_subnet_name
  databricks_private_subnet_address_prefix = var.databricks_private_subnet_address_prefix
  private_dns_zone_names                   = var.private_dns_zone_names
  create_blob_private_endpoint             = var.create_blob_private_endpoint
  tags                                     = var.tags
}
