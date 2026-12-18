output "vpn_gateway_ip" {
  description = "Public IP address of the site-to-site VPN gateway."
  value       = azurerm_public_ip.pip.ip_address
}

output "dc_private_ip" {
  description = "Private IP address of dc01."
  value       = azurerm_network_interface.dcnic.private_ip_address
}

output "dc02_private_ip" {
  description = "Private IP address of dc02. Null when enable_secondary_dc is false."
  value       = one(azurerm_network_interface.dc02[*].private_ip_address)
}

output "files_smb_mount" {
  description = "Example SMB mount command. The storage account key is Key Vault secret files-storage-key."
  value       = "net use Z: \\\\${local.storage_account_name}.file.core.windows.net\\${local.file_share_name} /u:${local.storage_account_name}"
}

output "key_vault_uri" {
  description = "URI of the Key Vault that stores the generated passwords and the file share key."
  value       = azurerm_key_vault.main.vault_uri
}

output "vm_admin_password_secret_id" {
  description = "Versionless ID of the domain controller administrator password secret."
  value       = azurerm_key_vault_secret.vm_admin_password.versionless_id
}

output "vpn_shared_key_secret_id" {
  description = "Versionless ID of the VPN pre-shared key secret."
  value       = azurerm_key_vault_secret.vpn_shared_key.versionless_id
}

output "files_storage_key_secret_id" {
  description = "Versionless ID of the Azure Files storage account key secret."
  value       = azurerm_key_vault_secret.files_storage_key.versionless_id
}

output "log_analytics_workspace_id" {
  description = "Resource ID of the Log Analytics workspace receiving diagnostic logs."
  value       = azurerm_log_analytics_workspace.main.id
}

output "recovery_vault_id" {
  description = "Resource ID of the Recovery Services vault backing up the domain controllers and Azure Files."
  value       = azurerm_recovery_services_vault.main.id
}
