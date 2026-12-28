variable "schema_names" {
  type        = list(string)
  description = "Databricks unity catalog schema names."
  default     = ["bronze", "silver", "gold", "elementary"]
}

variable "sql_warehouse_name" {
  type        = string
  description = "Databricks SQL warehouse name."
  default     = "cdebite-sql-warehouse"
}
variable "environment_catalog_names" {
  type        = set(string)
  description = "Fresh Unity Catalogs for isolated dbt development, test, and production environments."
  default     = ["cdebite_dev", "cdebite_test", "cdebite_prod"]
}
