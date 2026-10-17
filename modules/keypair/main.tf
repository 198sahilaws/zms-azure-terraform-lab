# One SSH key pair for the whole estate (a deliberate teaching choice carried
# over from AWS). The public key goes to admin_ssh_key on every Linux VM; the
# private key goes into the consolidated Key Vault secret as ssh_private_key.
#
# The AWS module also registered an aws_key_pair and could copy the key to an
# SSM SecureString. Azure has no key-pair resource, and the optional copy is
# dropped because the consolidated secret already carries the private key.

resource "tls_private_key" "this" {
  algorithm = "RSA"
  rsa_bits  = var.rsa_bits
}

locals {
  key_dir  = var.output_dir != "" ? var.output_dir : path.root
  key_path = "${local.key_dir}/${var.key_name}.pem"

  # pathexpand("~") is "/home/<user>" on Linux and macOS and "C:\Users\<user>"
  # on Windows, which is enough to pick the permission command below.
  is_windows = substr(pathexpand("~"), 0, 1) != "/"
}

resource "local_sensitive_file" "private_key" {
  count = var.write_private_key_file ? 1 : 0

  content              = tls_private_key.this.private_key_pem
  filename             = local.key_path
  file_permission      = "0600"
  directory_permission = "0700"
}

# file_permission is ignored on Windows, and OpenSSH on Windows refuses a key
# that other users can read. icacls removes inherited ACEs and grants read to
# the current user only. Non-fatal on purpose: icacls and chmod both fail on
# OneDrive, Google Drive, SMB and FAT volumes, and that does not matter because
# the control node reads the key from Key Vault, never from this file.
resource "terraform_data" "restrict_key_permissions" {
  count = var.write_private_key_file ? 1 : 0

  triggers_replace = [local_sensitive_file.private_key[0].id]

  provisioner "local-exec" {
    interpreter = local.is_windows ? ["PowerShell", "-NoProfile", "-NonInteractive", "-Command"] : ["/bin/sh", "-c"]
    command = (local.is_windows
      ? "icacls '${replace(abspath(local.key_path), "/", "\\")}' /inheritance:r /grant:r \"$${env:USERNAME}:(R)\""
      : "chmod 600 '${abspath(local.key_path)}'"
    )
    on_failure = continue
  }
}
