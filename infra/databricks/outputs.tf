
output "dbt_environment_catalog_names" {
  description = "Unity Catalog catalogs managed for dbt development, test, and production."
  value       = sort(tolist(var.environment_catalog_names))
}

output "dbt_environment_schema_names" {
  description = "Schemas provisioned in each dbt environment catalog."
  value       = sort(var.schema_names)
}
