output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "ecs_cluster_name" {
  value = module.ecs.cluster_name
}

output "ecs_service_name" {
  value = module.ecs.service_name
}

output "alb_dns_name" {
  description = "Sanity-check the service before wiring DNS; not the customer-facing hostname."
  value       = module.ecs.alb_dns_name
}

output "http_api_endpoint" {
  description = "Stable edge URL for the HTTP API ($default stage)."
  value       = module.api_gateway.http_api_endpoint
}

output "http_api_id" {
  value = module.api_gateway.http_api_id
}
