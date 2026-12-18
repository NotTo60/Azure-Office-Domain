variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "westeurope"
}

variable "rg_name" {
  description = "Resource group name for the office network, domain controller, and file share."
  type        = string
  default     = "rg-accounting-office"
}

variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be a GUID."
  }
}

variable "office_public_ip" {
  description = "Public IPv4 address of the office VPN device."
  type        = string

  validation {
    condition     = can(regex("^(?:[0-9]{1,3}\\.){3}[0-9]{1,3}$", var.office_public_ip))
    error_message = "office_public_ip must be an IPv4 address."
  }
}

variable "office_address_space" {
  description = "Office LAN CIDR, for example 192.168.1.0/24. Management rules allow this range across the VPN."
  type        = string

  validation {
    condition     = can(cidrhost(var.office_address_space, 0))
    error_message = "office_address_space must be a CIDR block, for example 192.168.1.0/24."
  }
}

variable "vpn_shared_key" {
  description = "IPsec pre-shared key. Leave null to generate one and store it in Key Vault. Configure the office firewall with the same value."
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition     = var.vpn_shared_key == null || (length(var.vpn_shared_key) >= 16 && length(var.vpn_shared_key) <= 128)
    error_message = "vpn_shared_key must be null or 16 to 128 characters."
  }
}

variable "vm_admin_username" {
  description = "Local administrator name for the domain controller VMs."
  type        = string
  default     = "azureadmin"
}

variable "vm_admin_password" {
  description = "Local administrator password for the domain controller VMs. Leave null to generate a password and store it in Key Vault."
  type        = string
  sensitive   = true
  default     = null

  validation {
    condition = var.vm_admin_password == null || (
      length(var.vm_admin_password) >= 12 &&
      length(var.vm_admin_password) <= 123 &&
      can(regex("[a-z]", var.vm_admin_password)) &&
      can(regex("[A-Z]", var.vm_admin_password)) &&
      can(regex("[0-9]", var.vm_admin_password)) &&
      can(regex("[^A-Za-z0-9]", var.vm_admin_password))
    )
    error_message = "vm_admin_password must be null or 12 to 123 characters containing upper, lower, number, and symbol."
  }
}

variable "storage_account_name" {
  description = "Globally unique name of the Premium Azure Files account."
  type        = string
  default     = "acctfiles01"

  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "storage_account_name must be 3-24 lowercase letters and numbers."
  }
}

variable "file_share_name" {
  description = "Azure Files share name."
  type        = string
  default     = "sharedfiles"
}

variable "file_quota_gb" {
  description = "Azure Files quota in GB. Premium file shares require at least 100."
  type        = number
  default     = 2048

  validation {
    condition     = var.file_quota_gb >= 100 && var.file_quota_gb <= 102400
    error_message = "file_quota_gb must be between 100 and 102400."
  }
}

variable "key_vault_name" {
  description = "Globally unique Key Vault name. 3-24 letters, numbers, and hyphens, starting with a letter."
  type        = string
  default     = "kv-acct-office01"

  validation {
    condition = (
      can(regex("^[a-zA-Z][a-zA-Z0-9-]{1,22}[a-zA-Z0-9]$", var.key_vault_name)) &&
      !strcontains(var.key_vault_name, "--")
    )
    error_message = "key_vault_name must be 3-24 characters, start with a letter, end with a letter or number, and not contain consecutive hyphens."
  }
}

variable "key_vault_allowed_ips" {
  description = "CIDRs allowed through the Key Vault firewall, including the public IP of the machine running Terraform as x.x.x.x/32. Azure services are bypassed. Empty denies all public clients."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for cidr in var.key_vault_allowed_ips : can(cidrhost(cidr, 0))])
    error_message = "key_vault_allowed_ips entries must be CIDR blocks. Use a /32 for a single address."
  }
}

variable "enable_secondary_dc" {
  description = "Deploy dc02 as a second domain controller VM for high availability. Promotion and replication are completed after apply. Defaults to false."
  type        = bool
  default     = false
}
