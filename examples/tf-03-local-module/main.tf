module "label" {
  source      = "./modules/label"
  name        = "baseline"
  environment = "non-production"
}

resource "terraform_data" "baseline" {
  input = module.label.tags
}

output "safety_boundary" {
  value = "This fixture has no provider, backend, credentials, or apply target."
}
