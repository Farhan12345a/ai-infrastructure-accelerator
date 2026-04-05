terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # backend "s3" { ... } — fill after state bucket exists; local state is fine for a spike.
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_slug
      Environment = var.environment
      Repo        = var.repository_name
    }
  }
}

module "vpc" {
  source = "./modules/vpc"

  project_slug       = var.project_slug
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  single_nat_gateway = var.single_nat_gateway
  additional_tags    = var.global_resource_tags
}

module "ecs" {
  source = "./modules/ecs"

  project_slug          = var.project_slug
  environment           = var.environment
  vpc_id                = module.vpc.vpc_id
  public_subnet_ids     = module.vpc.public_subnet_ids
  private_subnet_ids    = module.vpc.private_subnet_ids
  container_image       = var.api_container_image
  container_port        = var.api_container_port
  alb_listener_port     = var.alb_listener_port
  desired_count         = var.ecs_desired_count
  task_cpu              = var.ecs_task_cpu
  task_memory           = var.ecs_task_memory
  health_check_path     = var.api_health_check_path
  allowed_ingress_cidrs = var.alb_public_ingress_cidrs
  additional_tags       = var.global_resource_tags
}

module "api_gateway" {
  source = "./modules/api_gateway"

  project_slug          = var.project_slug
  environment           = var.environment
  vpc_id                = module.vpc.vpc_id
  private_subnet_ids    = module.vpc.private_subnet_ids
  alb_listener_arn      = module.ecs.alb_listener_arn
  alb_security_group_id = module.ecs.alb_security_group_id
  alb_listener_port     = var.alb_listener_port

  throttling_burst_limit = var.api_gw_burst_limit
  throttling_rate_limit  = var.api_gw_rate_limit
  additional_tags        = var.global_resource_tags

  depends_on = [module.ecs]
}

# VPC link ENIs are not covered by broad CIDR rules the way instance traffic is — pin the path to the link SG.
resource "aws_security_group_rule" "alb_ingress_from_vpc_link" {
  type                     = "ingress"
  description              = "HTTP API VPC link → ALB"
  from_port                = var.alb_listener_port
  to_port                  = var.alb_listener_port
  protocol                 = "tcp"
  security_group_id        = module.ecs.alb_security_group_id
  source_security_group_id = module.api_gateway.vpc_link_security_group_id
}
