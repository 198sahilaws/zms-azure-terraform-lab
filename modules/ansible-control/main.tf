# Private Ubuntu control node: pulls the Ansible repo and pushes
# configuration to the estate on systemd timers (push model, as on AWS).
#
# Tags: Role = ansible-control and OS = linux. The node joins role_ansible-control
# and os_linux, so site.yml's Linux baseline also converges the control node
# (it connects to itself over SSH by private IP, with the estate key). There is
# no Distro tag, so no distro_* group sets ansible_user; it falls through to
# the user running the ansible-* units, which is ubuntu.

locals {
  tags = merge(var.tags, { OS = "linux", Role = "ansible-control" })
}

resource "azurerm_network_interface" "this" {
  name                = "${var.base_name}-ansible-control-${var.suffix}-nic"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = local.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = var.private_ip == null ? "Dynamic" : "Static"
    private_ip_address            = var.private_ip
  }
}

resource "azurerm_linux_virtual_machine" "this" {
  name                = "${var.base_name}-ansible-control-${var.suffix}"
  computer_name       = "${var.base_name}-ansible-control"
  location            = var.location
  resource_group_name = var.resource_group_name
  size                = var.size
  zone                = var.zone

  network_interface_ids = [azurerm_network_interface.this.id]

  # Must be "ubuntu": the Ansible repo's ansible-*.service units run as
  # User=ubuntu, and the bootstrap chowns the repo to it.
  admin_username                  = "ubuntu"
  disable_password_authentication = true

  admin_ssh_key {
    username   = "ubuntu"
    public_key = var.ssh_public_key
  }

  source_image_reference {
    publisher = var.image.publisher
    offer     = var.image.offer
    sku       = var.image.sku
    version   = var.image.version
  }

  os_disk {
    name                 = "${var.base_name}-ansible-control-${var.suffix}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_storage_account_type
  }

  encryption_at_host_enabled = var.encryption_at_host_enabled
  secure_boot_enabled        = var.trusted_launch
  vtpm_enabled               = var.trusted_launch

  identity {
    type         = "UserAssigned"
    identity_ids = [var.identity_id]
  }

  # custom_data is ForceNew: changing any estate.env value rebuilds the node,
  # which is the point (cloud-init only runs on first boot).
  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    azure_location      = var.location
    subscription_id     = var.subscription_id
    identity_client_id  = var.identity_client_id
    resource_group      = var.inventory_resource_group
    key_vault_name      = var.key_vault_name
    secret_name         = var.secret_name
    estate              = var.estate
    control_repo_url    = var.control_repo_url
    control_repo_branch = var.control_repo_branch
    estate_minutes      = var.reconverge_minutes
    bootstrap_minutes   = max(5, floor(var.reconverge_minutes / 2))
  }))

  boot_diagnostics {}

  tags = local.tags
}
