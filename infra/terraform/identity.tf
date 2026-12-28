# Terraform creates the Entra application/service principal and stores its
# OAuth client credentials in Key Vault for the Airflow secrets backend.
data "azurerm_key_vault" "existing" {
  name                = var.key_vault_name
  resource_group_name = data.azurerm_resource_group.shared.name
}

resource "azuread_application_registration" "dbt" {
  display_name     = "cdebite-dbt-service-principal"
  description      = "Non-interactive identity used by Airflow to run dbt on Databricks."
  sign_in_audience = "AzureADMyOrg"
}

resource "azuread_service_principal" "dbt" {
  client_id = azuread_application_registration.dbt.client_id
}

resource "time_rotating" "dbt_client_secret" {
  rotation_days = 330
}

resource "azuread_application_password" "dbt" {
  application_id = azuread_application_registration.dbt.id
  display_name   = "terraform-managed"
  end_date       = timeadd(time_rotating.dbt_client_secret.id, "8760h")

  rotate_when_changed = {
    rotation = time_rotating.dbt_client_secret.id
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "azurerm_key_vault_secret" "dbt_client_id" {
  name         = "airflow-variables-databricks-client-id"
  key_vault_id = data.azurerm_key_vault.existing.id
  value        = azuread_application_registration.dbt.client_id
  content_type = "Airflow Databricks OAuth client ID"
}

resource "azurerm_key_vault_secret" "dbt_client_secret" {
  name         = "airflow-variables-databricks-client-secret"
  key_vault_id = data.azurerm_key_vault.existing.id
  value        = azuread_application_password.dbt.value
  content_type = "Airflow Databricks OAuth client secret"
}
