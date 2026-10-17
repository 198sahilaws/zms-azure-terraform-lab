variable "key_name" {
  description = "Base name of the key. The private key is written to <output_dir>/<key_name>.pem."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$", var.key_name))
    error_message = "key_name must be 1-64 characters: letters, digits, dot, underscore or hyphen."
  }
}

variable "rsa_bits" {
  description = "RSA key size. Azure accepts RSA keys of 2048 bits or more for admin_ssh_key."
  type        = number
  default     = 4096

  validation {
    condition     = contains([2048, 3072, 4096], var.rsa_bits)
    error_message = "rsa_bits must be 2048, 3072 or 4096."
  }
}

variable "write_private_key_file" {
  description = "Write the private key to a local .pem file for operator use. The control node never reads this file; it reads the key from the Key Vault secret."
  type        = bool
  default     = true
}

variable "output_dir" {
  description = "Directory for the .pem file. Empty means the root module directory (path.root), as in the AWS build."
  type        = string
  default     = ""
}
