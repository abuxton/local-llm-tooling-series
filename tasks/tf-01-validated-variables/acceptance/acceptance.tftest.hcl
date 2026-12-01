# Hidden acceptance tests: copied in by the harness after the agent finishes.
run "defaults" {
  command = plan

  assert {
    condition     = output.labels.environment == "non-production"
    error_message = "environment must default to non-production"
  }

  assert {
    condition     = output.labels.owner == "platform-team"
    error_message = "owner must default to platform-team"
  }

  assert {
    condition     = terraform_data.baseline.input.purpose == "local-llm-tooling-series"
    error_message = "purpose must be preserved"
  }
}

run "accepts_sandbox" {
  command = plan

  variables {
    environment = "sandbox"
    owner       = "team-2"
  }

  assert {
    condition     = output.labels.environment == "sandbox" && output.labels.owner == "team-2"
    error_message = "sandbox environment and a valid owner must be accepted"
  }
}

run "rejects_production" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_invalid_owner" {
  command = plan

  variables {
    owner = "Platform Team"
  }

  expect_failures = [var.owner]
}
