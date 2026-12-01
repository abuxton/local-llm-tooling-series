output "service_ports" {
  value = { for name, service in var.services : name => service.port }
}

output "public_services" {
  value = sort([for name, service in var.services : name if service.public])
}
