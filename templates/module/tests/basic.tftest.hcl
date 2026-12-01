# Offline, plan-only tests. Run with: make tf-test DIR=modules/__MODULE_NAME__

variables {
  name = "example"
}

run "id_and_tags" {
  command = plan

  assert {
    condition     = output.id == "non-production-example"
    error_message = "id should be <environment>-<name>."
  }

  assert {
    condition     = output.tags.managed_by == "terraform"
    error_message = "tags.managed_by should be terraform."
  }
}

run "rejects_bad_name" {
  command = plan

  variables {
    name = "Bad_Name"
  }

  expect_failures = [var.name]
}
