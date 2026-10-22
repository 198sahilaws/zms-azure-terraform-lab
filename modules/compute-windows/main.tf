# Windows Server workloads, ported from the AWS compute-windows module.
#
# Changes from AWS:
#   - Keyed by host key, not list position (decision 6). The AWS rule "the
#     first entry must be dc" becomes "exactly one host has role dc".
#   - computer_name is "<prefix>-<host key>", at most 15 characters; the Azure
#     resource name stays long.
#   - dc, adc and rodc always get a static private IP (Microsoft's guidance
#     for domain controllers; AWS ENI addresses were fixed for life anyway).
#   - The admin account comes from admin_username/admin_password, not from a
#     user-data script. WinRM is configured by Run Command (decision 3),
#     because Azure does not execute Windows custom_data.
#   - Windows Update off by default (patch_mode = Manual).
#   - No security group: the flat model lives in the subnet NSG, whose
#     AllowVnetInBound default admits WinRM 5986 from the control node.

locals {
  dc_roles = ["dc", "adc", "rodc"]

  hosts = {
    for k, h in var.hosts : k => merge(h, {
      name          = "${var.base_name}-${k}-${var.suffix}"
      computer_name = "${var.computer_name_prefix}-${k}"
      private_ip = (contains(local.dc_roles, h.role)
        ? coalesce(h.private_ip, cidrhost(var.subnet_cidr, lookup(var.dc_ip_host_numbers, h.role, 0)))
        : h.private_ip
      )

      # Contract tags last. Domain_Controller is decorative (no Ansible group
      # consumes it), kept for parity with AWS. ADDomain / ADNetBIOS are read
      # by the Ansible AD plays (windows-adds, -adc, -rodc, -domain-join) as
      # the forest to build or join; without them those plays use their
      # built-in alcor.co.in / ALCOR, so estates that set neither are unchanged.
      tags = merge(
        var.tags,
        h.tags,
        { OS = "windows", Role = h.role },
        { for tk, tv in { Domain_Controller = "Enabled" } : tk => tv if contains(local.dc_roles, h.role) },
        { for tk, tv in { ADDomain = var.ad_domain_name, ADNetBIOS = var.ad_netbios_name } : tk => tv if tv != "" },
      )
    })
  }
}

resource "azurerm_network_interface" "this" {
  for_each = local.hosts

  name                = "${each.value.name}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = each.value.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = each.value.private_ip == null ? "Dynamic" : "Static"
    private_ip_address            = each.value.private_ip
  }
}

resource "azurerm_windows_virtual_machine" "this" {
  for_each = local.hosts

  name                = each.value.name
  computer_name       = each.value.computer_name
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = coalesce(each.value.size, var.default_size)
  zone                = each.value.zone

  network_interface_ids = [azurerm_network_interface.this[each.key].id]

  admin_username = var.admin_username
  admin_password = var.admin_password

  source_image_reference {
    publisher = var.image.publisher
    offer     = var.image.offer
    sku       = var.image.sku
    version   = var.image.version
  }

  os_disk {
    name                 = "${each.value.name}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_storage_account_type
  }

  patch_mode                = var.patch_mode
  automatic_updates_enabled = var.patch_mode != "Manual"

  encryption_at_host_enabled = var.encryption_at_host_enabled
  secure_boot_enabled        = var.trusted_launch
  vtpm_enabled               = var.trusted_launch

  dynamic "identity" {
    for_each = length(var.identity_ids) > 0 ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = var.identity_ids
    }
  }

  boot_diagnostics {}

  tags = each.value.tags
}

# Editing winrm-bootstrap.ps1 re-runs it on every host on the next apply,
# without rebuilding the VMs. On AWS the same edit replaced the instances
# (user_data_replace_on_change), including the domain controller.
resource "azurerm_virtual_machine_run_command" "winrm_bootstrap" {
  for_each = var.bootstrap_winrm ? local.hosts : {}

  name               = "winrm-bootstrap"
  location           = var.location
  virtual_machine_id = azurerm_windows_virtual_machine.this[each.key].id

  source {
    script = file("${path.module}/winrm-bootstrap.ps1")
  }

  parameter {
    name  = "AdminUser"
    value = var.admin_username
  }

  tags = var.tags
}
