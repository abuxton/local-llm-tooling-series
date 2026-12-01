output "id" {
  value = "${var.environment}-${var.name}"
}

output "tags" {
  value = {
    name        = var.name
    environment = var.environment
    managed_by  = "terraform"
  }
}
