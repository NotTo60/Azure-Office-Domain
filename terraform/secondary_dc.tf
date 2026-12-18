# Optional second domain controller. This creates the VM only. Promote it
# and configure replication after apply; dc01 is left unchanged.
resource "azurerm_network_interface" "dc02" {
  count               = var.enable_secondary_dc ? 1 : 0
  name                = "dc02nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.default.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_network_interface_security_group_association" "dc02" {
  count                     = var.enable_secondary_dc ? 1 : 0
  network_interface_id      = azurerm_network_interface.dc02[0].id
  network_security_group_id = azurerm_network_security_group.dc.id
}

resource "azurerm_windows_virtual_machine" "dc02" {
  count                 = var.enable_secondary_dc ? 1 : 0
  name                  = "dc02"
  admin_username        = local.vm_admin_username
  admin_password        = local.vm_admin_password
  network_interface_ids = [azurerm_network_interface.dc02[0].id]
  location              = azurerm_resource_group.rg.location
  resource_group_name   = azurerm_resource_group.rg.name
  size                  = local.dc_vm_size
  provision_vm_agent    = true

  identity {
    type = "SystemAssigned"
  }

  source_image_reference {
    publisher = local.dc_image.publisher
    offer     = local.dc_image.offer
    sku       = local.dc_image.sku
    version   = local.dc_image.version
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  tags = local.tags
}
