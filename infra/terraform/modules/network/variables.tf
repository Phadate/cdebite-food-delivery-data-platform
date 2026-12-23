variable "resource_group_name" {
  type        = string
  description = "Resource group containing the network resources."
}

variable "location" {
  type        = string
  description = "Azure region for network resources."
}

variable "vnet_name" {
  type        = string
  description = "Virtual network name."
}

variable "vnet_address_space" {
  type        = string
  description = "Virtual network address space."
}

variable "databricks_nsg_name" {
  type        = string
  description = "Network security group name for Databricks subnets."
}

variable "private_endpoint_subnet_name" {
  type        = string
  description = "Private endpoint subnet name."
}

variable "private_endpoint_subnet_address_prefix" {
  type        = string
  description = "Private endpoint subnet address prefix."
}

variable "compute_subnet_name" {
  type        = string
  description = "compute subnet name."
}

variable "compute_subnet_address_prefix" {
  type        = string
  description = "compute subnet address prefix."
}

variable "databricks_public_subnet_name" {
  type        = string
  description = "Databricks public subnet name."
}

variable "databricks_public_subnet_address_prefix" {
  type        = string
  description = "Databricks public subnet address prefix."
}

variable "databricks_private_subnet_name" {
  type        = string
  description = "Databricks private subnet name."
}

variable "databricks_private_subnet_address_prefix" {
  type        = string
  description = "Databricks private subnet address prefix."
}

variable "private_dns_zone_names" {
  type        = list(string)
  description = "Private DNS zone names for platform private endpoints."
}

variable "create_blob_private_endpoint" {
  type        = bool
  default     = true
  description = "Create the Blob private endpoint private DNS zone and link."
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags applied to network resources."
}
