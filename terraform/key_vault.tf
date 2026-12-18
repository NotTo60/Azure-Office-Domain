data "azurerm_client_config" "current" {}

resource "random_password" "vm_admin" {
  count            = var.vm_admin_password == null ? 1 : 0
  length           = 24
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2
  special          = true
  override_special = "!#$%&*()-_=+[]{}:?"
}

resource "random_password" "vpn_shared_key" {
  count   = var.vpn_shared_key == null ? 1 : 0
  length  = 32
  special = false
}

resource "azurerm_key_vault" "main" {
  name                       = var.key_vault_name
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = true
  soft_delete_retention_days = 90

  # Public clients are denied unless listed. Azure services stay allowed so
  # backup and monitoring can reach the vault without opening it to the internet.
  public_network_access_enabled = true
  network_acls {
    bypass         = "AzureServices"
    default_action = "Deny"
    ip_rules       = var.key_vault_allowed_ips
  }

  tags = local.tags
}

resource "azurerm_role_assignment" "kv_secrets_officer" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Role assignment is eventually consistent. Wait before the first secret write.
resource "time_sleep" "kv_rbac_propagation" {
  depends_on = [azurerm_role_assignment.kv_secrets_officer]

  create_duration = "60s"
}

resource "azurerm_key_vault_secret" "vm_admin_password" {
  name         = "vm-admin-password"
  value        = local.vm_admin_password
  content_type = "text/plain"
  key_vault_id = azurerm_key_vault.main.id

  depends_on = [time_sleep.kv_rbac_propagation]
}

resource "azurerm_key_vault_secret" "vpn_shared_key" {
  name         = "vpn-shared-key"
  value        = local.vpn_shared_key
  content_type = "text/plain"
  key_vault_id = azurerm_key_vault.main.id

  depends_on = [time_sleep.kv_rbac_propagation]
}

resource "azurerm_key_vault_secret" "files_storage_key" {
  name         = "files-storage-key"
  value        = azurerm_storage_account.files.primary_access_key
  content_type = "text/plain"
  key_vault_id = azurerm_key_vault.main.id

  depends_on = [time_sleep.kv_rbac_propagation]
}
