module "compute" {
  source = "./modules/compute"

  resource_group_name    = azurerm_resource_group.data_platform.name
  location               = azurerm_resource_group.data_platform.location
  subnet_id              = module.network.compute_subnet_id
  public_ip_name         = var.compute_public_ip_name
  network_interface_name = var.compute_network_interface_name
  ip_configuration_name  = var.compute_ip_configuration_name
  vm_name                = var.compute_vm_name
  vm_size                = var.compute_vm_size
  admin_username         = var.compute_admin_username
  ssh_public_key         = var.compute_ssh_public_key
  os_disk_name           = var.compute_os_disk_name
  tags                   = var.tags
}

resource "azurerm_network_security_group" "compute" {
  name                = var.compute_network_security_group_name
  location            = azurerm_resource_group.data_platform.location
  resource_group_name = azurerm_resource_group.data_platform.name
  tags                = var.tags
}

resource "azurerm_network_security_rule" "compute_ssh_from_admin" {
  name                        = "Allow-SSH-From-Admin-IP"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "Tcp"
  source_port_range           = "*"
  destination_port_range      = "22"
  source_address_prefix       = var.compute_ssh_source_cidr
  destination_address_prefix  = "*"
  resource_group_name         = azurerm_resource_group.data_platform.name
  network_security_group_name = azurerm_network_security_group.compute.name
}

resource "azurerm_subnet_network_security_group_association" "compute" {
  subnet_id                 = module.network.compute_subnet_id
  network_security_group_id = azurerm_network_security_group.compute.id
}
