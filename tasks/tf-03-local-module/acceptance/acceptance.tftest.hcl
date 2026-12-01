run "root_uses_module" {
  command = plan

  assert {
    condition     = output.label_id == "non-production-baseline"
    error_message = "label_id must come from the label module"
  }

  assert {
    condition     = terraform_data.baseline.input.managed_by == "terraform"
    error_message = "terraform_data.baseline.input must be module.label.tags"
  }
}

run "module_in_isolation" {
  command = plan

  module {
    source = "./modules/label"
  }

  variables {
    name        = "x"
    environment = "sandbox"
  }

  assert {
    condition     = output.id == "sandbox-x"
    error_message = "id must be environment-name"
  }

  assert {
    condition     = output.tags == { name = "x", environment = "sandbox", managed_by = "terraform" }
    error_message = "tags must contain name, environment and managed_by"
  }
}
