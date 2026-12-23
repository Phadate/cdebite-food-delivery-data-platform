output "vm_id" {
  description = "Resource ID of the compute VM."
  value       = azurerm_linux_virtual_machine.this.id
}

output "principal_id" {
  description = "Principal ID of the compute VM system-assigned identity."
  value       = azurerm_linux_virtual_machine.this.identity[0].principal_id
}

output "public_ip_address" {
  description = "Public IP address assigned to the compute VM."
  value       = azurerm_public_ip.this.ip_address
}

output "private_ip_address" {
  description = "Private IP address assigned to the compute VM."
  value       = azurerm_network_interface.this.private_ip_address
}
