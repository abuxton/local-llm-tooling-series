variable "services" {
  type = map(object({
    port   = number
    public = bool
  }))

  default = {
    api = {
      port   = 8080
      public = false
    }
    web = {
      port   = 8443
      public = true
    }
  }

  validation {
    condition     = alltrue([for service in var.services : service.port >= 1024 && service.port <= 65535])
    error_message = "All ports must be between 1024 and 65535 inclusive."
  }
}
