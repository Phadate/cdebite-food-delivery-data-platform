output "virtual_network_id" {
  description = "Resource ID of the platform virtual network."
  value       = azurerm_virtual_network.this.id
}

output "private_endpoint_subnet_id" {
  description = "Resource ID of the private endpoint subnet."
  value       = azurerm_subnet.private_endpoint.id
}

output "compute_subnet_id" {
  description = "Resource ID of the compute subnet."
  value       = azurerm_subnet.compute.id
}

output "databricks_public_subnet_name" {
  description = "Databricks public subnet name."
  value       = azurerm_subnet.databricks_public.name
}

output "databricks_private_subnet_name" {
  description = "Databricks private subnet name."
  value       = azurerm_subnet.databricks_private.name
}

output "databricks_public_nsg_association_id" {
  description = "Resource ID of the public Databricks subnet NSG association."
  value       = azurerm_subnet_network_security_group_association.databricks_public.id
}

output "databricks_private_nsg_association_id" {
  description = "Resource ID of the private Databricks subnet NSG association."
  value       = azurerm_subnet_network_security_group_association.databricks_private.id
}

output "private_dns_zone_ids" {
  description = "Map of private DNS zone names to resource IDs."
  value       = { for name, zone in azurerm_private_dns_zone.this : name => zone.id }
}

