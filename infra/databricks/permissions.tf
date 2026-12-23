# Grant the same Databricks identity used to run Terraform/dbt the minimum
# Unity Catalog privileges required by the dbt Bronze and Silver models.
# Use per-principal databricks_grant resources so unrelated grants on these
# securables remain managed outside this Terraform root.
data "databricks_current_user" "dbt" {}

resource "databricks_grant" "dbt_catalog" {
  catalog = databricks_catalog.cdebite.name

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["USE_CATALOG"]
}

resource "databricks_grant" "dbt_bronze_schema" {
  schema = databricks_schema.this["bronze"].id

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["USE_SCHEMA", "CREATE_TABLE"]
}

resource "databricks_grant" "dbt_silver_schema" {
  schema = databricks_schema.this["silver"].id

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["USE_SCHEMA", "CREATE_TABLE"]
}

resource "databricks_grant" "dbt_landing_read" {
  external_location = databricks_external_location.this["landing"].name

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["READ_FILES"]
}

resource "databricks_grant" "dbt_managed_storage" {
  external_location = databricks_external_location.this["metastore"].name

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["CREATE_MANAGED_STORAGE"]
}
