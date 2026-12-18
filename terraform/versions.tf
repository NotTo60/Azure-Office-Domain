terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      # 5.x names: bgp_enabled, rbac_authorization_enabled, https_traffic_only_enabled,
      # and enabled_metric. VpnGw2 requires a Standard SKU public IP.
      version = "~> 5.16"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}
