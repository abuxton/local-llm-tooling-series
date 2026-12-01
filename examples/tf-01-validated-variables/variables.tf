variable "environment" {
  type    = string
  default = "non-production"

  validation {
    condition     = can(regex("^(non-production|sandbox)$", var.environment))
    error_message = "Environment must be either 'non-production' or 'sandbox'."
  }
}

variable "owner" {
  type    = string
  default = "platform-team"

  validation {
    condition     = can(regex("^([a-z][a-z0-9-]*)$", var.owner))
    error_message = "Owner must start with a lowercase letter, followed by lowercase letters, digits, and hyphens only."
  }
}
