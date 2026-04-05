output "cluster_id" {
  value = aws_ecs_cluster.this.id
}

output "cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "service_name" {
  value = aws_ecs_service.api.name
}

output "alb_arn" {
  description = "Application Load Balancer ARN — required for some integrations."
  value       = aws_lb.this.arn
}

output "alb_listener_arn" {
  description = "Listener ARN — HTTP API VPC link integration target."
  value       = aws_lb_listener.http.arn
}

output "alb_dns_name" {
  description = "Public DNS for smoke tests; production traffic should use API Gateway custom domain."
  value       = aws_lb.this.dns_name
}

output "alb_security_group_id" {
  value = aws_security_group.alb.id
}

output "task_security_group_id" {
  value = aws_security_group.service.id
}

output "target_group_arn" {
  value = aws_lb_target_group.api.arn
}
