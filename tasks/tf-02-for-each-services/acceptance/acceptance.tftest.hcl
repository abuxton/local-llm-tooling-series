run "defaults" {
  command = plan

  assert {
    condition     = length(terraform_data.service) == 2
    error_message = "two services must be planned by default"
  }

  assert {
    condition     = output.service_ports["api"] == 8080 && output.service_ports["web"] == 8443
    error_message = "service_ports must map names to ports"
  }

  assert {
    condition     = output.public_services == tolist(["web"])
    error_message = "public_services must list only public services"
  }

  assert {
    condition     = terraform_data.service["api"].input.environment == "non-production"
    error_message = "every service must be labelled non-production"
  }
}

run "sorted_public_services" {
  command = plan

  variables {
    services = {
      zeta  = { port = 9000, public = true }
      alpha = { port = 9001, public = true }
      mid   = { port = 9002, public = false }
    }
  }

  assert {
    condition     = output.public_services == tolist(["alpha", "zeta"])
    error_message = "public_services must be sorted"
  }
}

run "rejects_privileged_port" {
  command = plan

  variables {
    services = {
      api = { port = 80, public = false }
    }
  }

  expect_failures = [var.services]
}

run "rejects_out_of_range_port" {
  command = plan

  variables {
    services = {
      api = { port = 70000, public = false }
    }
  }

  expect_failures = [var.services]
}
