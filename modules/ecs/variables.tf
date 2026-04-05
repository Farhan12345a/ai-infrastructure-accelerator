variable "project_slug" {
  type = string
}

variable "environment" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  description = "Where the ALB listeners attach."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Where Fargate tasks get ENIs (no public IPs)."
  type        = list(string)
}

variable "container_image" {
  description = "ECR or Docker Hub image for the API container."
  type        = string
}

variable "container_port" {
  description = "Container listen port (target group attaches here)."
  type        = number
  default     = 80
}

variable "alb_listener_port" {
  description = "Internet-facing listener port; API Gateway VPC link and browsers hit this."
  type        = number
  default     = 80
}

variable "desired_count" {
  type    = number
  default = 2
}

variable "task_cpu" {
  description = "Fargate CPU units (256, 512, 1024, ...)."
  type        = number
  default     = 512
}

variable "task_memory" {
  description = "Fargate memory in MB; must be valid for chosen CPU."
  type        = number
  default     = 1024
}

variable "health_check_path" {
  description = "ALB health check path; align with your container’s readiness endpoint."
  type        = string
  default     = "/"
}

variable "enable_container_insights" {
  type    = bool
  default = true
}

variable "additional_tags" {
  type    = map(string)
  default = {}
}

variable "allowed_ingress_cidrs" {
  description = "Who can reach the ALB listener port (often 0.0.0.0/0 when debugging without API Gateway)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}
