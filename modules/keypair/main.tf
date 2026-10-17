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
# that other users can read. icacls removes inherited ACEs and grants the
# current user Read and Delete, nothing else. Non-fatal on purpose: icacls and
# chmod both fail on OneDrive, Google Drive, SMB and FAT volumes, and that does
# not matter because the control node reads the key from Key Vault, never from
# this file.
#
# WHY DELETE, AND WHY THE DESTROY STEP. This used to grant (R) only. Windows
# then lets you delete the file only if the FOLDER grants "delete subfolders
# and files", which a folder inheriting the usual Modify rights from a drive
# root (D:\projects\...) does not. The local provider's destroy ignores the
# error from removing the file, so `terraform destroy` reported success and
# left the .pem behind, one per apply (each carries that apply's suffix).
# OpenSSH only checks WHO holds rights on the key, not which rights, so (R,D)
# for the owner is as acceptable to it as (R).
#
# The destroy-time step also cleans up keys written by the old (R)-only
# version: the file's owner can always rewrite its ACL, so it re-grants Full
# Control and then deletes. A destroy provisioner may only read `self`, so the
# path and OS are carried in `input`. State written by the old version has no
# `input`; run `terraform apply` once (an in-place update of this resource)
# before the next destroy, or that one key is left for you to delete by hand.
resource "terraform_data" "restrict_key_permissions" {
  count = var.write_private_key_file ? 1 : 0

  triggers_replace = [local_sensitive_file.private_key[0].id]

  input = {
    path    = local.is_windows ? replace(abspath(local.key_path), "/", "\\") : abspath(local.key_path)
    windows = local.is_windows
  }

  provisioner "local-exec" {
    interpreter = local.is_windows ? ["PowerShell", "-NoProfile", "-NonInteractive", "-Command"] : ["/bin/sh", "-c"]
    command = (local.is_windows
      ? "icacls '${replace(abspath(local.key_path), "/", "\\")}' /inheritance:r /grant:r \"$${env:USERNAME}:(R,D)\""
      : "chmod 600 '${abspath(local.key_path)}'"
    )
    on_failure = continue
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = try(self.input.windows, false) ? ["PowerShell", "-NoProfile", "-NonInteractive", "-Command"] : ["/bin/sh", "-c"]
    command = (try(self.input.path, "") == ""
      ? "echo keypair: no key path in state, nothing to remove"
      : (try(self.input.windows, false)
        ? "$p = '${try(self.input.path, "")}'; if (Test-Path -LiteralPath $p) { icacls $p /grant:r \"$${env:USERNAME}:(F)\" | Out-Null; Remove-Item -LiteralPath $p -Force }"
        : "rm -f '${try(self.input.path, "")}'"
      )
    )
    on_failure = continue
  }
}
