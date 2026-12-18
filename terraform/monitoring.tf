resource "azurerm_log_analytics_workspace" "main" {
  name                           = "law-accounting-office"
  location                       = azurerm_resource_group.rg.location
  resource_group_name            = azurerm_resource_group.rg.name
  sku                            = "PerGB2018"
  retention_in_days              = 30
  local_authentication_enabled   = false
  internet_ingestion_access_type = "Enabled"
  internet_query_access_type     = "Enabled"

  tags = local.tags
}

locals {
  diagnostic_settings = {
    key_vault = {
      target_resource_id = azurerm_key_vault.main.id
      log_categories     = ["AuditEvent"]
      metric_categories  = ["AllMetrics"]
    }
    nsg = {
      target_resource_id = azurerm_network_security_group.dc.id
      log_categories     = ["NetworkSecurityGroupEvent", "NetworkSecurityGroupRuleCounter"]
      metric_categories  = []
    }
    vpn_gateway = {
      target_resource_id = azurerm_virtual_network_gateway.vpngw.id
      log_categories     = ["GatewayDiagnosticLog", "TunnelDiagnosticLog", "RouteDiagnosticLog", "IKEDiagnosticLog"]
      metric_categories  = ["AllMetrics"]
    }
    vnet = {
      target_resource_id = azurerm_virtual_network.vnet.id
      log_categories     = ["VMProtectionAlerts"]
      metric_categories  = ["AllMetrics"]
    }
    files = {
      target_resource_id = "${azurerm_storage_account.files.id}/fileServices/default"
      log_categories     = ["StorageRead", "StorageWrite", "StorageDelete"]
      metric_categories  = ["Transaction"]
    }
    recovery_vault = {
      target_resource_id = azurerm_recovery_services_vault.main.id
      log_categories = [
        "AzureBackupReport",
        "CoreAzureBackup",
        "AddonAzureBackupAlerts",
        "AddonAzureBackupJobs",
        "AddonAzureBackupPolicy",
        "AddonAzureBackupProtectedInstance",
        "AddonAzureBackupStorage",
      ]
      metric_categories = ["Health"]
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "main" {
  for_each = local.diagnostic_settings

  name                       = "diag-${each.key}"
  target_resource_id         = each.value.target_resource_id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  dynamic "enabled_log" {
    for_each = each.value.log_categories
    content {
      category = enabled_log.value
    }
  }

  dynamic "enabled_metric" {
    for_each = each.value.metric_categories
    content {
      category = enabled_metric.value
    }
  }
}
