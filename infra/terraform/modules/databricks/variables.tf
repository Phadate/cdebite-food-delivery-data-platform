variable "workspace_name" {
  type        = string
  description = "Azure Databricks workspace name."
}

variable "resource_group_name" {
  type        = string
  description = "Resource group containing the Databricks workspace."
}

variable "location" {
  type        = string
  description = "Azure region for the Databricks workspace."
}

variable "managed_resource_group_name" {
  type        = string
  description = "Resource group managed by Azure Databricks."
}

variable "access_connector_name" {
  type        = string
  description = "Azure Databricks access connector name."
}

variable "virtual_network_id" {
  type        = string
  description = "Virtual network ID used by Databricks."
}

variable "public_subnet_name" {
  type        = string
  description = "Databricks public subnet name."
}

variable "private_subnet_name" {
  type        = string
  description = "Databricks private subnet name."
}

variable "public_subnet_nsg_association_id" {
  type        = string
  description = "Public Databricks subnet NSG association resource ID."
}

variable "private_subnet_nsg_association_id" {
  type        = string
  description = "Private Databricks subnet NSG association resource ID."
}

variable "public_network_access_enabled" {
  type        = bool
  default     = true
  description = "Whether public network access is enabled."
}

variable "infrastructure_encryption_enabled" {
  type        = bool
  default     = true
  description = "Whether infrastructure encryption is enabled."
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags applied to Databricks resources."
}
