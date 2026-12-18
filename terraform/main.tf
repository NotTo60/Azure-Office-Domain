locals {
  location             = var.location
  rg_name              = var.rg_name
  subscription_id      = var.subscription_id
  office_public_ip     = var.office_public_ip
  office_address_space = var.office_address_space
  vpn_shared_key       = coalesce(var.vpn_shared_key, one(random_password.vpn_shared_key[*].result))
  vm_admin_username    = var.vm_admin_username
  vm_admin_password    = coalesce(var.vm_admin_password, one(random_password.vm_admin[*].result))
  storage_account_name = var.storage_account_name
  file_share_name      = var.file_share_name
  file_quota_gb        = var.file_quota_gb

  management_source_prefixes = tolist(setunion(
    toset(azurerm_virtual_network.vnet.address_space),
    toset([var.office_address_space]),
  ))

  # Standard_B1s is retired. B2als_v2 is a current 2 vCPU / 4 GiB burstable size.
  dc_vm_size = "Standard_B2als_v2"
  dc_image = {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter"
    version   = "latest"
  }

  tags = {
    project    = "azure-office-domain"
    managed_by = "terraform"
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy                                = false
      purge_soft_deleted_certificates_on_destroy                  = false
      purge_soft_deleted_keys_on_destroy                          = false
      purge_soft_deleted_secrets_on_destroy                       = false
      purge_soft_deleted_hardware_security_modules_on_destroy     = false
      purge_soft_deleted_hardware_security_module_keys_on_destroy = false
      recover_soft_deleted_key_vaults                             = true
      recover_soft_deleted_secrets                                = true
    }

    recovery_service {
      # Keep recovery points when a backed-up VM is removed. Do not purge them.
      vm_backup_stop_protection_and_retain_data_on_destroy = true
      purge_protected_items_from_vault_on_destroy          = false
    }
  }

  subscription_id = local.subscription_id
}

resource "azurerm_resource_group" "rg" {
  name     = local.rg_name
  location = local.location
  tags     = local.tags
}

# VNet and Subnets
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-office"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags
}
resource "azurerm_subnet" "default" {
  name                 = "default"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]

  # Required for the storage account firewall to allow this subnet.
  service_endpoint {
    service = "Microsoft.Storage"
  }
}
resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.255.0/27"]
}

# VPN Gateway
resource "azurerm_public_ip" "pip" {
  name                = "vpn-gateway-pip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}
resource "azurerm_virtual_network_gateway" "vpngw" {
  name                = "vnet-gateway"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  type                = "Vpn"
  vpn_type            = "RouteBased"
  active_active       = false
  bgp_enabled         = false
  sku                 = "VpnGw2"
  ip_configuration {
    name                          = "vnetGatewayConfig"
    public_ip_address_id          = azurerm_public_ip.pip.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
  tags = local.tags
}
resource "azurerm_local_network_gateway" "lng" {
  name                = "office-lng"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  gateway_address     = local.office_public_ip
  address_space       = [local.office_address_space]
  tags                = local.tags
}
resource "azurerm_virtual_network_gateway_connection" "vpn" {
  name                       = "office-vpn-connection"
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  virtual_network_gateway_id = azurerm_virtual_network_gateway.vpngw.id
  local_network_gateway_id   = azurerm_local_network_gateway.lng.id
  type                       = "IPsec"
  connection_protocol        = "IKEv2"
  shared_key                 = local.vpn_shared_key
  tags                       = local.tags
}

# Storage Account + Azure Files w/ AD Kerberos
resource "azurerm_storage_account" "files" {
  name                              = local.storage_account_name
  resource_group_name               = azurerm_resource_group.rg.name
  location                          = local.location
  account_kind                      = "FileStorage"
  account_tier                      = "Premium"
  account_replication_type          = "LRS"
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  infrastructure_encryption_enabled = true
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false

  # Public clients are denied. The office VPN peer IP is allowed without a
  # /32 prefix, which this resource rejects. The server subnet is allowed
  # through its storage service endpoint. Azure Backup uses the service bypass.
  network_rules {
    default_action             = "Deny"
    bypass                     = ["AzureServices"]
    ip_rules                   = [var.office_public_ip]
    virtual_network_subnet_ids = [azurerm_subnet.default.id]
  }

  # Azure Files AD authentication will be configured manually after DC promotion
  # to ensure proper domain setup and avoid placeholder value issues
  tags = local.tags
}
resource "azurerm_storage_share" "share" {
  name               = local.file_share_name
  storage_account_id = azurerm_storage_account.files.id
  quota              = local.file_quota_gb
}

# Windows DC VM
resource "azurerm_network_interface" "dcnic" {
  name                = "dcnic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.default.id
    private_ip_address_allocation = "Dynamic"
  }
  tags = local.tags
}

# Inbound only, from the VNet address space and the office VPN CIDR.
# RDP, SSH, and WinRM are denied from the Internet. Azure NSGs are stateful,
# so replies to allowed flows do not need outbound rules. Outbound stays on
# the Azure defaults so the DC can still reach Windows Update.
# Host traffic with 168.63.129.16 is not filtered by an NSG unless a rule
# targets an AzurePlatform* service tag; this group does not.
# GatewaySubnet is intentionally not associated: a deny-all here would drop
# GatewayManager traffic and break the VPN.
resource "azurerm_network_security_group" "dc" {
  name                = "nsg-dc"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  security_rule {
    name                       = "AllowActiveDirectoryTcp"
    description                = "AD DS, DNS, and SMB from the VNet and office VPN"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["53", "88", "135", "139", "389", "445", "464", "636", "3268", "3269", "9389", "49152-65535"]
    source_address_prefixes    = local.management_source_prefixes
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "AllowActiveDirectoryUdp"
    description                = "DNS, Kerberos, NTP, LDAP, and NetBIOS from the VNet and office VPN"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_ranges    = ["53", "88", "123", "137", "138", "389", "464"]
    source_address_prefixes    = local.management_source_prefixes
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "AllowRdpFromVnetAndOffice"
    description                = "RDP only from the VNet and the office VPN address space"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
    source_address_prefixes    = local.management_source_prefixes
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "DenyManagementFromInternet"
    description                = "Block RDP, SSH, and WinRM from the internet"
    priority                   = 200
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["22", "3389", "5985", "5986"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }

  # The built-in AllowAzureLoadBalancerInBound rule is priority 65001.
  # DenyAllOtherInbound below would override it, so keep probe traffic allowed.
  security_rule {
    name                       = "AllowAzureLoadBalancer"
    description                = "Preserve Azure Load Balancer probes above the explicit deny"
    priority                   = 3900
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "AzureLoadBalancer"
    destination_address_prefix = "*"
  }

  # Overrides the built-in AllowVNetInBound rule (priority 65000).
  security_rule {
    name                       = "DenyAllOtherInbound"
    description                = "Block inbound traffic that is not required for the DC"
    priority                   = 4000
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = local.tags
}

resource "azurerm_subnet_network_security_group_association" "default" {
  subnet_id                 = azurerm_subnet.default.id
  network_security_group_id = azurerm_network_security_group.dc.id
}

resource "azurerm_network_interface_security_group_association" "dc" {
  network_interface_id      = azurerm_network_interface.dcnic.id
  network_security_group_id = azurerm_network_security_group.dc.id
}

resource "azurerm_windows_virtual_machine" "dc" {
  name                  = "dc01"
  admin_username        = local.vm_admin_username
  admin_password        = local.vm_admin_password
  network_interface_ids = [azurerm_network_interface.dcnic.id]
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

# Note: VM extensions will be configured manually after successful deployment
# to avoid conflicts and ensure proper domain setup
