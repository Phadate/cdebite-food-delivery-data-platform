locals {
  storage_account_name                 = data.terraform_remote_state.azure.outputs.storage_account_name
  access_connector_id                  = data.terraform_remote_state.azure.outputs.databricks_access_connector_id
  dbt_service_principal_application_id = data.terraform_remote_state.azure.outputs.dbt_service_principal_application_id
}

resource "databricks_storage_credential" "access_connector" {
  name = "cdebite-access-connector"

  azure_managed_identity {
    access_connector_id = local.access_connector_id
  }

  comment = "Managed identity used by Databricks to access ADLS Gen2."
}

locals {
  container_names = ["landing", "bronze", "silver", "gold", "metastore"]
}

resource "databricks_external_location" "this" {
  for_each = toset(local.container_names)

  name = "cdebite-${each.key}"
  url  = "abfss://${each.key}@${local.storage_account_name}.dfs.core.windows.net/"

  credential_name = databricks_storage_credential.access_connector.name
  comment         = "CDEBite ${each.key} ADLS Gen2 container."
}

resource "databricks_sql_endpoint" "this" {
  name                      = var.sql_warehouse_name
  cluster_size              = "2X-Small"
  max_num_clusters          = 1
  auto_stop_mins            = 15
  enable_photon             = false
  spot_instance_policy      = "COST_OPTIMIZED"
  enable_serverless_compute = true
  warehouse_type            = "PRO"
}
