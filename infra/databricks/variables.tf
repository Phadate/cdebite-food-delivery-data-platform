variable "catalog_name" {
  type        = string
  description = "Databricks unity catalog name."
  default     = "cdebite"
}

variable "schema_names" {
  type        = list(string)
  description = "Databricks unity catalog schema names."
  default     = ["bronze", "silver", "gold"]
}

variable "sql_warehouse_name" {
  type        = string
  description = "Databricks SQL warehouse name."
  default     = "cdebite-sql-warehouse"
}