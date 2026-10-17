# Linux SSH bastion in the public subnet, ported from the AWS `bastion`
# module. More load-bearing than on AWS: there is no Session Manager fallback
# and Azure Bastion is not deployed (decision 4).
#
# Tags: Role = bastion and deliberately no OS tag (as on AWS), so it joins
# role_bastion but no os_* group and is never configured by Ansible.
#
# Two NSGs must both allow inbound SSH: the public subnet NSG (network module)
# and this NIC NSG, which narrows it to tcp/22 for this host.
#
# The AWS cloud-init (package_update plus SSM agent) is dropped: SSM has no
# Azure counterpart and the package update was incidental.

locals {
  name = "${var.base_name}-bastion-${var.suffix}"
  tags = merge(var.tags, { Role = "bastion" })
}

resource "azurerm_public_ip" "this" {
  count = var.create_public_ip ? 1 : 0

  name                = "${local.name}-pip"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

resource "azurerm_network_security_group" "this" {
  name                = "${local.name}-nsg"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.tags

  security_rule {
    name                       = "allow-ssh-inbound"
    description                = "SSH from bastion_allowed_cidrs"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefixes    = var.bastion_allowed_cidrs
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "this" {
  name                = "${local.name}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = one(azurerm_public_ip.this[*].id)
  }
}

resource "azurerm_network_interface_security_group_association" "this" {
  network_interface_id      = azurerm_network_interface.this.id
  network_security_group_id = azurerm_network_security_group.this.id
}

resource "azurerm_linux_virtual_machine" "this" {
  name                = local.name
  computer_name       = "${var.base_name}-bastion"
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = var.size
  zone                = var.zone

  network_interface_ids = [azurerm_network_interface.this.id]

  admin_username                  = var.admin_username
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = var.ssh_public_key
  }

  source_image_reference {
    publisher = var.image.publisher
    offer     = var.image.offer
    sku       = var.image.sku
    version   = var.image.version
  }

  os_disk {
    name                 = "${local.name}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_storage_account_type
  }

  encryption_at_host_enabled = var.encryption_at_host_enabled
  secure_boot_enabled        = var.trusted_launch
  vtpm_enabled               = var.trusted_launch

  boot_diagnostics {}

  tags = local.tags

  depends_on = [azurerm_network_interface_security_group_association.this]
}
