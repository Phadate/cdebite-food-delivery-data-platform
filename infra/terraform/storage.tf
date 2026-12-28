module "storage" {
  source = "./modules/storage"

  storage_account_name   = "${var.storage_account_name_prefix}${random_string.storage_suffix.result}"
  resource_group_name    = azurerm_resource_group.data_platform.name
  location               = azurerm_resource_group.data_platform.location
  container_names        = distinct(concat(var.storage_container_names, ["airflow-logs"]))
  network_default_action = var.storage_network_default_action
  tags                   = var.tags
}
