resource "terraform_data" "service" {
  for_each = var.services

  input = {
    name        = each.key
    port        = each.value.port
    public      = each.value.public
    environment = "non-production"
  }
}

output "safety_boundary" {
  value = "This fixture has no provider, backend, credentials, or apply target."
}
