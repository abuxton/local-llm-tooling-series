output "id" {
  description = "Composite identifier: <environment>-<name>."
  value       = local.id
}

output "tags" {
  description = "Standard tags for this module."
  value       = local.tags
}
