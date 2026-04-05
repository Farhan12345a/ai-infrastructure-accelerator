output "http_api_id" {
  value = aws_apigatewayv2_api.this.id
}

output "http_api_endpoint" {
  description = "Invoke URL for the $default stage (no trailing slash)."
  value       = aws_apigatewayv2_api.this.api_endpoint
}

output "vpc_link_id" {
  value = aws_apigatewayv2_vpc_link.this.id
}

output "vpc_link_security_group_id" {
  description = "Ingress on the ALB security group should allow this SG on alb_listener_port (see root aws_security_group_rule)."
  value       = aws_security_group.vpc_link.id
}
