variable "resource_group_name" {
  type        = string
  description = "Resource group containing the compute VM."
}

variable "location" {
  type        = string
  description = "Azure region for the compute VM."
}

variable "subnet_id" {
  type        = string
  description = "compute subnet resource ID."
}

variable "public_ip_name" {
  type        = string
  description = "compute public IP resource name."
}

variable "network_interface_name" {
  type        = string
  description = "compute network interface name."
}

variable "ip_configuration_name" {
  type        = string
  description = "compute NIC IP configuration name."
}

variable "vm_name" {
  type        = string
  description = "compute virtual machine name."
}

variable "vm_size" {
  type        = string
  description = "compute virtual machine size."
}

variable "admin_username" {
  type        = string
  description = "compute VM administrator username."
}

variable "ssh_public_key" {
  type        = string
  description = "SSH public key accepted by the compute VM."
  default     = "~/.ssh/id_ed25519.pub"
}

variable "os_disk_name" {
  type        = string
  description = "compute VM OS disk name."
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Tags applied to compute resources."
}
