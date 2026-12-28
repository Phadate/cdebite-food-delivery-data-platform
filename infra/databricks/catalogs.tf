locals {
  environment_schema_instances = {
    for item in flatten([
      for catalog_name in var.environment_catalog_names : [
        for schema_name in var.schema_names : {
          key          = "${catalog_name}.${schema_name}"
          catalog_name = catalog_name
          schema_name  = schema_name
        }
      ]
    ]) : item.key => item
  }
}

resource "databricks_catalog" "environment" {
  for_each = var.environment_catalog_names

  name          = each.value
  storage_root  = "${databricks_external_location.this["metastore"].url}${each.value}/"
  comment       = "CDEBite dbt ${replace(each.value, "cdebite_", "")} environment catalog."
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [databricks_external_location.this["metastore"]]
}

resource "databricks_schema" "environment" {
  for_each = local.environment_schema_instances

  catalog_name  = databricks_catalog.environment[each.value.catalog_name].name
  name          = each.value.schema_name
  comment       = "dbt ${each.value.schema_name} schema in ${each.value.catalog_name}."
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "databricks_service_principal" "dbt" {
  count = local.dbt_service_principal_application_id == "" ? 0 : 1

  application_id = local.dbt_service_principal_application_id
  display_name   = "dbt-service-principal"
  force          = true
}

resource "databricks_entitlements" "dbt" {
  count = length(databricks_service_principal.dbt)

  service_principal_id  = databricks_service_principal.dbt[0].id
  workspace_access      = true
  databricks_sql_access = true
}
