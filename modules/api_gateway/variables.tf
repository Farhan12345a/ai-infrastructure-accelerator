variable "project_slug" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  description = "Subnets where API Gateway creates VPC link ENIs (private is the usual choice)."
  type        = list(string)
}

variable "alb_listener_arn" {
  description = "HTTP listener on the ALB — HTTP API integrations use this ARN as integration_uri."
  type        = string
}

variable "alb_security_group_id" {
  description = "ALB security group; VPC link traffic must be allowed from the link’s ENI security group."
  type        = string
}

variable "alb_listener_port" {
  description = "Must match the ALB listener port (ECS module alb_listener_port)."
  type        = number
  default     = 80
}

variable "throttling_burst_limit" {
  type    = number
  default = 100
}

variable "throttling_rate_limit" {
  type    = number
  default = 50
}

variable "additional_tags" {
  type    = map(string)
  default = {}
}
