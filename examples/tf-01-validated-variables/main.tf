resource "terraform_data" "baseline" {
  input = {
    purpose     = "local-llm-tooling-series"
    environment = var.environment
    owner       = var.owner
  }
}

output "safety_boundary" {
  value = "This fixture has no provider, backend, credentials, or apply target."
}
