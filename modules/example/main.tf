# example module.
#
# Starts with only Terraform-core resources so it validates and tests offline
# with no provider, credentials or backend. Add a provider deliberately and
# only after human review.

locals {
  id = "${var.environment}-${var.name}"
  tags = {
    name        = var.name
    environment = var.environment
    managed_by  = "terraform"
    module      = "example"
  }
}

resource "terraform_data" "this" {
  input = local.tags
}
