# Soft delete is always on for Recovery Services vaults in azurerm 5.x
# (soft_delete_enabled was removed). Immutability stays Unlocked so a lab
# can still be destroyed; set it to Locked after production cutover.
resource "azurerm_recovery_services_vault" "main" {
  name                = "rsv-accounting-office"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Standard"
  storage_mode_type   = "GeoRedundant"
  immutability        = "Unlocked"

  monitoring {
    alerts_for_all_job_failures_enabled = true
  }

  tags = local.tags
}

resource "azurerm_backup_policy_vm" "dc" {
  name                = "policy-dc-daily"
  resource_group_name = azurerm_resource_group.rg.name
  recovery_vault_name = azurerm_recovery_services_vault.main.name
  timezone            = "UTC"

  backup {
    frequency = "Daily"
    time      = "23:00"
  }

  retention_daily {
    count = 30
  }

  retention_weekly {
    count    = 12
    weekdays = ["Sunday"]
  }
}

resource "azurerm_backup_protected_vm" "dc" {
  resource_group_name = azurerm_resource_group.rg.name
  recovery_vault_name = azurerm_recovery_services_vault.main.name
  source_vm_id        = azurerm_windows_virtual_machine.dc.id
  backup_policy_id    = azurerm_backup_policy_vm.dc.id
}

resource "azurerm_backup_protected_vm" "dc02" {
  count               = var.enable_secondary_dc ? 1 : 0
  resource_group_name = azurerm_resource_group.rg.name
  recovery_vault_name = azurerm_recovery_services_vault.main.name
  source_vm_id        = azurerm_windows_virtual_machine.dc02[0].id
  backup_policy_id    = azurerm_backup_policy_vm.dc.id
}

resource "azurerm_backup_policy_file_share" "files" {
  name                = "policy-files-daily"
  resource_group_name = azurerm_resource_group.rg.name
  recovery_vault_name = azurerm_recovery_services_vault.main.name
  timezone            = "UTC"
  backup_tier         = "vault-standard"

  backup {
    frequency = "Daily"
    time      = "23:00"
  }

  # Local snapshots stay under the daily vault retention, which Azure requires
  # for the vault-standard tier, and under the 200 snapshot cap.
  snapshot_retention_in_days = 5

  retention_daily {
    count = 30
  }

  retention_weekly {
    count    = 12
    weekdays = ["Sunday"]
  }
}

resource "azurerm_backup_container_storage_account" "files" {
  resource_group_name = azurerm_resource_group.rg.name
  recovery_vault_name = azurerm_recovery_services_vault.main.name
  storage_account_id  = azurerm_storage_account.files.id
}

resource "azurerm_backup_protected_file_share" "share" {
  resource_group_name       = azurerm_resource_group.rg.name
  recovery_vault_name       = azurerm_recovery_services_vault.main.name
  source_storage_account_id = azurerm_backup_container_storage_account.files.storage_account_id
  source_file_share_name    = azurerm_storage_share.share.name
  backup_policy_id          = azurerm_backup_policy_file_share.files.id
}
