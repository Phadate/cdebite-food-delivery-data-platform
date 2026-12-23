terraform {
  required_providers {
    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.0"
    }
  }
}

data "terraform_remote_state" "azure" {
  backend = "azurerm"

  config = {
    resource_group_name  = "CDC_Lakehouse_Lab"
    storage_account_name = "sttfstatecdcdev001"
    container_name       = "tfstate"
    key                  = "cdebite.terraform.tfstate"
    use_azuread_auth     = true
  }
}

provider "databricks" {
  host = data.terraform_remote_state.azure.outputs.databricks_workspace_url
}
