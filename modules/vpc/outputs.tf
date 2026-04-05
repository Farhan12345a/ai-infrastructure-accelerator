output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Public subnets — ALB, NAT, optional jump hosts."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private subnets — ECS tasks, RDS, etc."
  value       = aws_subnet.private[*].id
}

output "nat_gateway_ids" {
  description = "NAT gateway resource IDs (length 1 when single_nat_gateway = true)."
  value       = aws_nat_gateway.this[*].id
}

output "availability_zones" {
  description = "AZs actually used by this VPC layout."
  value       = var.availability_zones
}
