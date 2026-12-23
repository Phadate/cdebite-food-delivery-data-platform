resource "azurerm_resource_group" "data_platform" {
  name     = var.data_platform_resource_group_name
  location = var.location
  tags     = var.tags
}

resource "random_string" "storage_suffix" {
  length  = 6
  special = false
  upper   = false
}
