output "data_platform_resource_group_name" {
  description = "Dedicated resource group for storage and Databricks."
  value       = azurerm_resource_group.data_platform.name
}

output "shared_resource_group_name" {
  description = "Existing shared resource group containing state and Key Vault."
  value       = data.azurerm_resource_group.shared.name
}

output "key_vault_uri" {
  description = "URI of the existing CDEBite Key Vault."
  value       = azurerm_key_vault.cdebite.vault_uri
}

output "storage_account_name" {
  description = "Name of the provisioned ADLS Gen2 account."
  value       = module.storage.storage_account_name
}

output "storage_account_id" {
  description = "Resource ID of the provisioned ADLS Gen2 account."
  value       = module.storage.storage_account_id
}

output "storage_account_primary_dfs_endpoint" {
  description = "Primary Azure Data Lake Storage endpoint."
  value       = module.storage.primary_dfs_endpoint
}

output "storage_container_names" {
  description = "Private ADLS Gen2 container names."
  value       = module.storage.container_names
}

output "databricks_workspace_url" {
  description = "Azure Databricks workspace URL."
  value       = module.databricks.workspace_url
}

output "databricks_managed_resource_group_name" {
  description = "Resource group managed by Azure Databricks."
  value       = module.databricks.managed_resource_group_name
}

output "databricks_access_connector_id" {
  description = "Azure Databricks access connector ID."
  value       = module.databricks.access_connector_id
}

output "databricks_workspace_id" {
  description = "Azure Databricks workspace ID."
  value       = module.databricks.workspace_id
}

output "dbt_service_principal_application_id" {
  description = "Client ID for the Airflow dbt runtime service principal."
  value       = azuread_application_registration.dbt.client_id
}

output "virtual_network_id" {
  description = "Resource ID of the platform virtual network."
  value       = module.network.virtual_network_id
}
