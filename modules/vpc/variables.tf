# -----------------------------------------------------------------------------
# VPC module — networking baseline for ECS and private data-plane traffic.
# -----------------------------------------------------------------------------

variable "project_slug" {
  description = "Short name used in resource tags and Name prefixes (e.g. acme-rag-api)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.project_slug))
    error_message = "project_slug must be 3–32 chars: lowercase letters, digits, hyphens only."
  }
}

variable "environment" {
  description = "Deployment stage; drives conservative defaults in higher environments."
  type        = string
}

variable "vpc_cidr" {
  description = "IPv4 CIDR for the VPC. Keep /16 unless you have a strong reason not to."
  type        = string
  default     = "10.42.0.0/16"
}

variable "availability_zones" {
  description = "Explicit AZ list (same region as the provider). Two AZs minimum for the ALB."
  type        = list(string)
}

variable "public_subnet_newbits" {
  description = "Additional bits beyond vpc_cidr prefix for each public subnet (/16 + 4 => /20 per slice)."
  type        = number
  default     = 4
}

variable "private_subnet_newbits" {
  description = "Same idea as public_subnet_newbits but for private app subnets."
  type        = number
  default     = 4
}

variable "single_nat_gateway" {
  description = "If true, one NAT in AZ[0] — cheaper, AZ loss drops egress from private subnets."
  type        = bool
  default     = true
}

variable "enable_dns_hostnames" {
  type    = bool
  default = true
}

variable "enable_dns_support" {
  type    = bool
  default = true
}

variable "additional_tags" {
  description = "Merged into all taggable resources in this module."
  type        = map(string)
  default     = {}
}
