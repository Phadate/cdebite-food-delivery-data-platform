variable "storage_account_name" {
  type        = string
  description = "Globally unique ADLS Gen2 storage account name."
}

variable "resource_group_name" {
  type        = string
  description = "Existing resource group containing the storage account."
}

variable "location" {
  type        = string
  description = "Azure region for the storage account."
}

variable "container_names" {
  type        = list(string)
  description = "Private ADLS Gen2 container names."
}

variable "network_default_action" {
  type        = string
  default     = "Allow"
  description = "Default action for traffic to the storage account public endpoint during the approved development period."

  validation {
    condition     = contains(["Allow", "Deny"], var.network_default_action)
    error_message = "network_default_action must be Allow or Deny."
  }
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags applied to the storage account."
}
