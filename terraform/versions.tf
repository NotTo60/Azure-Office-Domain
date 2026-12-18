terraform {
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      # This configuration uses the 4.x schema: storage_account_id (added in
      # 4.9.0) and enable_bgp (removed in 5.0). 4.x also defaults the public
      # IP SKU to Standard, which VpnGw2 requires.
      version = "~> 5.16"
    }
  }
}
