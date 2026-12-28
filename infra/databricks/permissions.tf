data "databricks_current_user" "dbt" {}

locals {
  service_principal_configured = local.dbt_service_principal_application_id != ""
  service_principal_catalogs = local.service_principal_configured ? {
    for catalog_name, catalog in databricks_catalog.environment : catalog_name => catalog
  } : {}
  service_principal_schemas = local.service_principal_configured ? {
    for schema_key, schema in databricks_schema.environment : schema_key => schema
  } : {}
}

# Interactive development can write only to the isolated development catalog.
resource "databricks_grant" "developer_dev_catalog" {
  catalog = databricks_catalog.environment["cdebite_dev"].name

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["USE_CATALOG"]
}

resource "databricks_grant" "developer_dev_schema" {
  for_each = {
    for key, schema in databricks_schema.environment : key => schema
    if startswith(key, "cdebite_dev.")
  }

  schema     = each.value.id
  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["USE_SCHEMA", "CREATE_TABLE", "MODIFY", "SELECT"]
}

resource "databricks_grant" "developer_landing_read" {
  external_location = databricks_external_location.this["landing"].name

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["READ_FILES"]
}

resource "databricks_grant" "developer_managed_storage" {
  external_location = databricks_external_location.this["metastore"].name

  principal  = data.databricks_current_user.dbt.user_name
  privileges = ["CREATE_MANAGED_STORAGE"]
}

# Automated runs use a dedicated service identity in all three environments.
resource "databricks_grant" "service_principal_catalog" {
  for_each = local.service_principal_catalogs

  catalog = each.value.name

  principal  = local.dbt_service_principal_application_id
  privileges = ["USE_CATALOG"]

  depends_on = [databricks_service_principal.dbt]
}

resource "databricks_grant" "service_principal_schema" {
  for_each = local.service_principal_schemas

  schema = each.value.id

  principal  = local.dbt_service_principal_application_id
  privileges = ["USE_SCHEMA", "CREATE_TABLE", "MODIFY", "SELECT"]

  depends_on = [databricks_service_principal.dbt]
}

resource "databricks_grant" "service_principal_landing_read" {
  count = local.service_principal_configured ? 1 : 0

  external_location = databricks_external_location.this["landing"].name

  principal  = local.dbt_service_principal_application_id
  privileges = ["READ_FILES"]

  depends_on = [databricks_service_principal.dbt]
}

resource "databricks_grant" "service_principal_managed_storage" {
  count = local.service_principal_configured ? 1 : 0

  external_location = databricks_external_location.this["metastore"].name

  principal  = local.dbt_service_principal_application_id
  privileges = ["CREATE_MANAGED_STORAGE"]

  depends_on = [databricks_service_principal.dbt]
}

# This resource is authoritative for the SQL warehouse ACL. Review existing
# grants before applying so access for other users is not unintentionally lost.
resource "databricks_permissions" "dbt_sql_warehouse" {
  count = local.service_principal_configured ? 1 : 0

  sql_endpoint_id = databricks_sql_endpoint.this.id

  access_control {
    service_principal_name = local.dbt_service_principal_application_id
    permission_level       = "CAN_USE"
  }

  access_control {
    user_name        = data.databricks_current_user.dbt.user_name
    permission_level = "CAN_MANAGE"
  }
}
