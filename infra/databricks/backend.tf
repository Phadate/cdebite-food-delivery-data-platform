terraform {
  backend "azurerm" {
    resource_group_name  = "CDC_Lakehouse_Lab"
    storage_account_name = "sttfstatecdcdev001"
    container_name       = "tfstate"
    key                  = "cdebites.databricks.tfstate"
    use_azuread_auth     = true
  }
}