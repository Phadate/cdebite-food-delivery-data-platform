output "workspace_id" {
  description = "Resource ID of the Azure Databricks workspace."
  value       = azurerm_databricks_workspace.this.id
}

output "workspace_url" {
  description = "Azure Databricks workspace URL."
  value       = azurerm_databricks_workspace.this.workspace_url
}

output "managed_resource_group_name" {
  description = "Resource group managed by Azure Databricks."
  value       = azurerm_databricks_workspace.this.managed_resource_group_name
}

output "access_connector_id" {
  description = "Resource ID of the Databricks access connector."
  value       = azurerm_databricks_access_connector.this.id
}

output "access_connector_principal_id" {
  description = "Principal ID of the Databricks access connector identity."
  value       = azurerm_databricks_access_connector.this.identity[0].principal_id
}
