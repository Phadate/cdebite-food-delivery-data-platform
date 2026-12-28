variable "subscription_id" {
  type        = string
  description = "Azure subscription ID."
}

variable "location" {
  type        = string
  default     = "northeurope"
  description = "Azure region for the dedicated CDEBite resource group."
}

variable "data_platform_resource_group_name" {
  type        = string
  default     = "rg-cdebite-data-platform"
  description = "Dedicated resource group for storage and Databricks."
}

variable "shared_resource_group_name" {
  type        = string
  default     = "CDC_Lakehouse_Lab"
  description = "Existing shared resource group containing state and Key Vault."
}

variable "key_vault_name" {
  type        = string
  default     = "cdebitekv"
  description = "Existing CDEBite Azure Key Vault name."
}

variable "key_vault_location" {
  type        = string
  default     = "polandcentral"
  description = "Location of the existing CDEBite Key Vault."
}

variable "storage_account_name_prefix" {
  type        = string
  default     = "stcdebite"
  description = "Prefix for the globally unique ADLS Gen2 account name."
}

variable "storage_container_names" {
  type        = list(string)
  default     = ["landing", "bronze", "silver", "gold", "metastore"]
  description = "ADLS Gen2 containers for raw and modeled data; Terraform also ensures the dedicated airflow-logs container exists."
}

variable "storage_network_default_action" {
  type        = string
  default     = "Allow"
  description = "Default ADLS public-endpoint firewall action. Keep Allow only during the approved development period; restore Deny when the project is ready for production networking."

  validation {
    condition     = contains(["Allow", "Deny"], var.storage_network_default_action)
    error_message = "storage_network_default_action must be Allow or Deny."
  }
}

variable "create_blob_private_endpoint" {
  type        = bool
  default     = true
  description = "Create the Blob private endpoint and private DNS resources."
}

variable "databricks_workspace_name" {
  type        = string
  default     = "cdebite-databricks"
  description = "Azure Databricks workspace name."
}

variable "databricks_managed_resource_group_name" {
  type        = string
  default     = "rg-cdebite-databricks-managed"
  description = "Managed resource group created by Azure Databricks."
}

variable "databricks_access_connector_name" {
  type        = string
  default     = "cdebite-databricks-access-connector"
  description = "Azure Databricks access connector name."
}

variable "vnet_name" {
  type        = string
  default     = "vnet-cdebite-data-platform"
  description = "Platform virtual network name."
}

variable "vnet_address_space" {
  type        = string
  default     = "10.0.0.0/24"
  description = "Platform virtual network address space."
}

variable "databricks_nsg_name" {
  type        = string
  default     = "nsg-cdebite-databricks"
  description = "Network security group for Databricks subnets."
}

variable "private_endpoint_subnet_name" {
  type        = string
  default     = "snet-private-endpoints"
  description = "Private endpoint subnet name."
}

variable "private_endpoint_subnet_address_prefix" {
  type        = string
  default     = "10.0.0.0/28"
  description = "Private endpoint subnet address prefix."
}

variable "compute_subnet_name" {
  type        = string
  default     = "snet-cdebite-prod-compute"
  description = "compute subnet name."
}

variable "compute_subnet_address_prefix" {
  type        = string
  default     = "10.0.0.240/28"
  description = "compute subnet address prefix."
}

variable "compute_network_security_group_name" {
  type        = string
  default     = "nsg-cdebite-compute"
  description = "Network security group for the compute subnet."
}

variable "compute_ssh_source_cidr" {
  type        = string
  description = "Single trusted public IPv4 CIDR allowed to SSH to the compute subnet, normally an address ending in /32."

  validation {
    condition     = can(cidrhost(var.compute_ssh_source_cidr, 0))
    error_message = "compute_ssh_source_cidr must be a valid IPv4 or IPv6 CIDR."
  }
}

variable "compute_public_ip_name" {
  type        = string
  default     = "pip-cdebite-prod-compute"
  description = "compute public IP resource name."
}

variable "compute_network_interface_name" {
  type        = string
  default     = "nic-cdebite-prod-compute"
  description = "compute network interface name."
}

variable "compute_ip_configuration_name" {
  type        = string
  default     = "ipconfig-cdebite-prod-compute"
  description = "compute NIC IP configuration name."
}

variable "compute_vm_name" {
  type        = string
  default     = "vm-cdebite-prod-compute"
  description = "compute virtual machine name."
}

variable "compute_vm_size" {
  type        = string
  default     = "Standard_B2ms"
  description = "compute virtual machine size."
}

variable "compute_admin_username" {
  type        = string
  default     = "phadate"
  description = "compute VM administrator username."
}

variable "compute_ssh_public_key" {
  type        = string
  description = "SSH public key accepted by the compute VM."
  default     = "~/.ssh/id_ed25519.pub"
}

variable "compute_os_disk_name" {
  type        = string
  default     = "osdisk-cdebite-prod-compute"
  description = "compute VM OS disk name."
}

variable "databricks_public_subnet_name" {
  type        = string
  default     = "snet-databricks-public"
  description = "Databricks public subnet name."
}

variable "databricks_public_subnet_address_prefix" {
  type        = string
  default     = "10.0.0.64/26"
  description = "Databricks public subnet address prefix."
}

variable "databricks_private_subnet_name" {
  type        = string
  default     = "snet-databricks-private"
  description = "Databricks private subnet name."
}

variable "databricks_private_subnet_address_prefix" {
  type        = string
  default     = "10.0.0.128/26"
  description = "Databricks private subnet address prefix."
}

variable "private_dns_zone_names" {
  type = list(string)
  default = [
    "privatelink.dfs.core.windows.net",
    "privatelink.vaultcore.azure.net",
    "privatelink.azuredatabricks.net",
    "privatelink.blob.core.windows.net",
  ]
  description = "Private DNS zones for platform private endpoints."
}

variable "tags" {
  type = map(string)
  default = {
    Environment = "production"
    Project     = "CDEBite"
    ManagedBy   = "Terraform"
  }
  description = "Tags applied to platform resources."
}

variable "runtime_principal_object_id" {
  type        = string
  description = "Object ID of the service principal that runs the ingestion workloads."
}
