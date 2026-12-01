variable "name" {
  description = "Name used to label resources created by the __MODULE_NAME__ module."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.name))
    error_message = "name must be 2-31 chars of lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Deployment environment label."
  type        = string
  default     = "non-production"
}
