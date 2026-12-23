resource "azurerm_databricks_access_connector" "this" {
  name                = var.access_connector_name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_databricks_workspace" "this" {
  name                             = var.workspace_name
  resource_group_name              = var.resource_group_name
  location                         = var.location
  sku                              = "premium"
  managed_resource_group_name      = var.managed_resource_group_name
  access_connector_id              = azurerm_databricks_access_connector.this.id
  default_storage_firewall_enabled = false

  public_network_access_enabled         = var.public_network_access_enabled
  infrastructure_encryption_enabled     = var.infrastructure_encryption_enabled
  network_security_group_rules_required = "NoAzureDatabricksRules"
  tags                                  = var.tags

  custom_parameters {
    virtual_network_id                                   = var.virtual_network_id
    public_subnet_name                                   = var.public_subnet_name
    public_subnet_network_security_group_association_id  = var.public_subnet_nsg_association_id
    private_subnet_name                                  = var.private_subnet_name
    private_subnet_network_security_group_association_id = var.private_subnet_nsg_association_id
    no_public_ip                                         = true
  }
}
