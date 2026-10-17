variable "base_name" {
  description = "naming.base_name."
  type        = string
}

variable "suffix" {
  description = "naming.suffix."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group that holds the identities."
  type        = string
}

variable "resource_group_id" {
  description = "ID of the estate resource group. The control node gets Reader here so the azure_rm inventory plugin can list VMs and NICs."
  type        = string
}

variable "tags" {
  description = "naming.tags."
  type        = map(string)
  default     = {}
}

variable "create_control_identity" {
  description = "Create the Ansible control node's user-assigned identity."
  type        = bool
  default     = true
}

variable "assign_inventory_reader" {
  description = "Grant the control identity Reader on the estate resource group (replaces the AWS ec2-inventory-read policy)."
  type        = bool
  default     = true
}

variable "create_workload_identity" {
  description = "Create a shared identity for workload VMs. Only needed if workloads read from an artifact storage account (the AWS artifact_bucket case)."
  type        = bool
  default     = false
}

variable "grant_artifact_read" {
  description = "Grant the workload identity Storage Blob Data Reader on artifact_storage_account_id. A separate flag, because an ID produced by another module is unknown at plan time and cannot drive count."
  type        = bool
  default     = false
}

variable "artifact_storage_account_id" {
  description = "Storage account ID for workload artifact reads. Required when grant_artifact_read is true."
  type        = string
  default     = ""
  nullable    = false
}
