# Windows RDP bastion in the public subnet, ported from the AWS
# `bastion-windows` module.
#
# Not configured by Ansible: OS = bastion produces an os_bastion group with no
# group_vars and no converge plays. Role = bastion as on the Linux bastion.
#
# WinRM over HTTPS (5986) IS enabled (bootstrap_winrm, default true), with the
# same winrm-bootstrap.ps1 and Run Command as the Windows workloads, so that the
# control node can run the flow tests' F5/F6 probes from here
# (playbooks/flow-bastion.yml in the Ansible repo). That is the only use:
# converge never targets the bastion. Set bootstrap_winrm = false to keep it
# fully unmanaged, as on AWS.
#
# The AWS <powershell> user-data (local admin, SSM agent, enable RDP) is not
# needed: Azure creates the admin from admin_username/admin_password, RDP is
# enabled on Azure Windows images, and SSM has no counterpart.
#
# (The AWS module header mentioned optional SSH access it never implemented;
# that note is not carried over.)

locals {
  name = "${var.base_name}-bastion-win-${var.suffix}"
  tags = merge(var.tags, { OS = "bastion", Role = "bastion" })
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
    name                       = "allow-rdp-inbound"
    description                = "RDP from bastion_allowed_cidrs"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "3389"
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

resource "azurerm_windows_virtual_machine" "this" {
  name                = local.name
  computer_name       = "${var.computer_name_prefix}-bastion"
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = var.size
  zone                = var.zone

  network_interface_ids = [azurerm_network_interface.this.id]

  admin_username = var.admin_username
  admin_password = var.admin_password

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

  patch_mode                = var.patch_mode
  automatic_updates_enabled = var.patch_mode != "Manual"

  encryption_at_host_enabled = var.encryption_at_host_enabled
  secure_boot_enabled        = var.trusted_launch
  vtpm_enabled               = var.trusted_launch

  boot_diagnostics {}

  tags = local.tags

  depends_on = [azurerm_network_interface_security_group_association.this]
}

# The workloads' script (modules/compute-windows), not a copy, so there is one
# version to maintain. Editing it re-runs it here on the next apply, without
# rebuilding the VM. It reuses an existing self-signed certificate, so a re-run
# is harmless.
resource "azurerm_virtual_machine_run_command" "winrm_bootstrap" {
  count = var.bootstrap_winrm ? 1 : 0

  name               = "winrm-bootstrap"
  location           = var.location
  virtual_machine_id = azurerm_windows_virtual_machine.this.id

  source {
    script = file("${path.module}/../compute-windows/winrm-bootstrap.ps1")
  }

  parameter {
    name  = "AdminUser"
    value = var.admin_username
  }

  tags = local.tags
}
