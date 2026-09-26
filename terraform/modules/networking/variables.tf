variable "workload_name" {
  description = "Short name for the workload. Becomes part of every resource name."
  type        = string

  validation {
    condition     = length(var.workload_name) >= 3 && length(var.workload_name) <= 10
    error_message = "workload_name must be 3-10 characters."
  }
}

variable "environment" {
  description = "Deployment environment. Drives naming."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be one of: dev, test, prod."
  }
}

variable "location" {
  description = "Azure region for everything this module creates, e.g. \"westus\"."
  type        = string
}

variable "location_short" {
  description = <<-EOT
    Short code for var.location, used in resource names (e.g. "wus" for
    West US, "cnc" for Canada Central). A variable rather than a lookup
    table so each environment states it explicitly and names are
    predictable from the environment's main.tf alone.
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z]{2,5}$", var.location_short))
    error_message = "location_short must be 2-5 lowercase letters."
  }
}

variable "resource_group_name" {
  description = "Existing resource group to deploy into (this module does not create one)."
  type        = string
}

variable "dmz_vnet_cidr" {
  description = "Address space for the DMZ (Demilitarized Zone) VNet."
  type        = string
}

variable "dmz_subnet_cidr" {
  description = "Address prefix for the DMZ subnet."
  type        = string
}

variable "internal_vnet_cidr" {
  description = "Address space for the internal VNet (holds App and Data subnets)."
  type        = string
}

variable "app_subnet_cidr" {
  description = "Address prefix for the App subnet, inside the internal VNet."
  type        = string
}

variable "data_subnet_cidr" {
  description = "Address prefix for the Data subnet, inside the internal VNet."
  type        = string
}

variable "app_port" {
  description = "Port the App tier listens on. DMZ may reach App only on this port."
  type        = number
  default     = 8443
}

variable "db_port" {
  description = "Port the Data tier listens on (1433, SQL Server / Azure SQL). App may reach Data only on this port."
  type        = number
  default     = 1433
}
