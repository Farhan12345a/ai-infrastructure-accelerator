variable "aws_region" {
  description = "Region where every resource in this stack is created."
  type        = string
  default     = "us-east-1"
}

variable "project_slug" {
  description = "Stable project key for naming (VPC, cluster, API idempotency)."
  type        = string
  default     = "corp-rag-edge"
}

variable "environment" {
  description = "Logical env — affects log retention and whether we lean toward cost or durability."
  type        = string
  default     = "dev"
}

variable "repository_name" {
  description = "Tag-only hint for on-call; swap to your Git remote name."
  type        = string
  default     = "ai-infrastructure-accelerator"
}

variable "vpc_cidr" {
  type    = string
  default = "10.42.0.0/16"
}

variable "availability_zones" {
  description = "Must exist in aws_region; two entries is enough for the ALB + HA story."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "single_nat_gateway" {
  type    = bool
  default = true
}

variable "api_container_image" {
  description = "Image the ECS service runs — typically `${account}.dkr.ecr.region.amazonaws.com/repo:tag`."
  type        = string
  # Default image listens on 80 and answers GET / — swap when you ship your API container.
  default = "public.ecr.aws/docker/library/nginx:alpine"
}

variable "api_container_port" {
  description = "Container port must match the process inside the image (nginx official = 80)."
  type        = number
  default     = 80
}

variable "alb_listener_port" {
  type    = number
  default = 80
}

variable "api_health_check_path" {
  description = "ALB target group check; nginx default image serves / on 80 — override image or path together."
  type        = string
  default     = "/"
}

variable "ecs_desired_count" {
  type    = number
  default = 2
}

variable "ecs_task_cpu" {
  type    = number
  default = 512
}

variable "ecs_task_memory" {
  type    = number
  default = 1024
}

variable "alb_public_ingress_cidrs" {
  description = "Direct-to-ALB access; lock down if API Gateway is the only client you want."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "api_gw_burst_limit" {
  type    = number
  default = 100
}

variable "api_gw_rate_limit" {
  type    = number
  default = 50
}

variable "global_resource_tags" {
  description = "Optional map merged into module-level additional_tags."
  type        = map(string)
  default     = {}
}
