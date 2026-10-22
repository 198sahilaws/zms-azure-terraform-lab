# One module for every Linux distribution, replacing compute-ubuntu,
# compute-rhel, compute-sles and compute-amazonlinux. The four AWS copies were
# the root cause of the "feature exists in one copy only" review findings.
#
# Dropped from AWS, with reasons:
#   - Per-module security group and trusted_cidrs: subnet NSGs carry the flat
#     model (AllowVnetInBound) and, in network-ringfence, the ring fence.
#   - metadata_options (IMDSv2): Azure IMDS always requires the Metadata
#     header and has no setting.
#   - lifecycle.ignore_changes = [ami]: version = "latest" is stored as the
#     literal string and does not churn the plan. Re-image with -replace.
#   - SSM agent user-data: no Azure counterpart; the Azure VM agent ships in
#     the images.

locals {
  hosts = {
    for k, h in var.hosts : k => merge(h, {
      # image_key: Ubuntu may omit os_version (24.04); rhel and sles always set it.
      name      = "${var.base_name}-${k}-${var.suffix}"
      image_key = "${h.distro}-${h.os_version != null ? h.os_version : "24.04"}"
      admin     = var.admin_usernames[h.distro]

      # Contract tags last, so neither var.tags nor host tags can change them.
      # OSVersion whenever a version is given: always on rhel and sles, as on
      # AWS, and on ubuntu only when os_version is set explicitly, so existing
      # Ubuntu hosts (no os_version) keep exactly the tags they have.
      tags = merge(
        var.tags,
        h.tags,
        { OS = "linux", Distro = h.distro, Role = h.role },
        { for tk, tv in { OSVersion = h.os_version } : tk => tv if tv != null },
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
    subnet_id                     = coalesce(each.value.subnet_id, var.subnet_id)
    private_ip_address_allocation = each.value.private_ip == null ? "Dynamic" : "Static"
    private_ip_address            = each.value.private_ip
  }
}

resource "azurerm_linux_virtual_machine" "this" {
  for_each = local.hosts

  name                = each.value.name
  computer_name       = "${var.base_name}-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = coalesce(each.value.size, var.default_size)
  zone                = each.value.zone

  network_interface_ids = [azurerm_network_interface.this[each.key].id]

  admin_username                  = each.value.admin
  disable_password_authentication = true

  admin_ssh_key {
    username   = each.value.admin
    public_key = var.ssh_public_key
  }

  source_image_reference {
    publisher = var.images[each.value.image_key].publisher
    offer     = var.images[each.value.image_key].offer
    sku       = var.images[each.value.image_key].sku
    version   = var.images[each.value.image_key].version
  }

  os_disk {
    name                 = "${each.value.name}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_storage_account_type
    disk_size_gb         = var.os_disk_size_gb
  }

  encryption_at_host_enabled = var.encryption_at_host_enabled
  secure_boot_enabled        = var.trusted_launch
  vtpm_enabled               = var.trusted_launch

  custom_data = var.custom_data == null ? null : base64encode(var.custom_data)

  dynamic "identity" {
    for_each = length(var.identity_ids) > 0 ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = var.identity_ids
    }
  }

  # Managed storage. Serial console and boot logs replace SSM Session Manager
  # as the way into a host whose network or cloud-init failed.
  boot_diagnostics {}

  tags = each.value.tags
}
