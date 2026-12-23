output "storage_account_id" {
  description = "Resource ID of the ADLS Gen2 account."
  value       = azurerm_storage_account.this.id
}

output "storage_account_name" {
  description = "Name of the ADLS Gen2 account."
  value       = azurerm_storage_account.this.name
}

output "primary_dfs_endpoint" {
  description = "Primary Azure Data Lake Storage endpoint."
  value       = azurerm_storage_account.this.primary_dfs_endpoint
}

output "container_names" {
  description = "Names of the private ADLS Gen2 containers."
  value       = keys(azurerm_storage_container.this)
}
