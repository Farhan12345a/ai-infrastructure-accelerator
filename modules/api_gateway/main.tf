locals {
  base_tags = merge(
    {
      Project     = var.project_slug
      Environment = var.environment
      ManagedBy   = "terraform"
      Module      = "api_gateway"
    },
    var.additional_tags,
  )

  api_name = "${var.project_slug}-http-${var.environment}"
}

# ENIs for the VPC link live in these subnets; keep them away from public subnets unless you have a reason.
resource "aws_security_group" "vpc_link" {
  name        = "${var.project_slug}-vpclink-sg-${var.environment}"
  description = "API Gateway VPC link → ALB on the task port only."
  vpc_id      = var.vpc_id

  egress {
    description     = "To ALB listener (HTTP API forwards to this port on the ALB)."
    from_port       = var.alb_listener_port
    to_port         = var.alb_listener_port
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  # No ingress required from the internet; API Gateway manages link traffic.
  tags = merge(local.base_tags, { Name = "${var.project_slug}-vpclink-sg" })
}

resource "aws_apigatewayv2_vpc_link" "this" {
  name               = "${var.project_slug}-link-${var.environment}"
  security_group_ids = [aws_security_group.vpc_link.id]
  subnet_ids         = var.private_subnet_ids

  tags = local.base_tags
}

resource "aws_apigatewayv2_api" "this" {
  name          = local.api_name
  protocol_type = "HTTP"
  description   = "Edge entry for ${var.project_slug} (${var.environment})"

  cors_configuration {
    allow_headers = ["content-type", "authorization", "x-request-id"]
    allow_methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"]
    allow_origins = ["*"]
    max_age       = 3600
  }

  tags = local.base_tags
}

resource "aws_apigatewayv2_integration" "alb" {
  api_id = aws_apigatewayv2_api.this.id

  integration_type       = "HTTP_PROXY"
  integration_method     = "ANY"
  integration_uri        = var.alb_listener_arn
  connection_type        = "VPC_LINK"
  connection_id          = aws_apigatewayv2_vpc_link.this.id
  payload_format_version = "1.0"
  timeout_milliseconds   = 30000
}

resource "aws_apigatewayv2_route" "catch_all" {
  api_id    = aws_apigatewayv2_api.this.id
  route_key = "ANY /{proxy+}"

  target = "integrations/${aws_apigatewayv2_integration.alb.id}"
}

resource "aws_apigatewayv2_route" "root" {
  api_id    = aws_apigatewayv2_api.this.id
  route_key = "ANY /"

  target = "integrations/${aws_apigatewayv2_integration.alb.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true

  depends_on = [aws_cloudwatch_log_resource_policy.apigw]

  default_route_settings {
    throttling_burst_limit = var.throttling_burst_limit
    throttling_rate_limit  = var.throttling_rate_limit
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.access.arn
    # Single-line JSON mapping; API Gateway substitutes $context.* at edge.
    format = "{\"requestId\":\"$context.requestId\",\"routeKey\":\"$context.routeKey\",\"status\":\"$context.status\",\"integrationMs\":\"$context.integrationLatency\",\"responseMs\":\"$context.responseLatency\"}"
  }

  tags = local.base_tags
}

resource "aws_cloudwatch_log_group" "access" {
  name              = "/aws/apigateway/${local.api_name}/access"
  retention_in_days = var.environment == "prod" ? 90 : 14

  tags = local.base_tags
}

resource "aws_cloudwatch_log_resource_policy" "apigw" {
  policy_name = "${var.project_slug}-apigw-logs-${var.environment}"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AllowAPIGatewayPush"
      Effect = "Allow"
      Principal = {
        Service = "apigateway.amazonaws.com"
      }
      Action = [
        "logs:CreateLogStream",
        "logs:PutLogEvents",
      ]
      Resource = "${aws_cloudwatch_log_group.access.arn}:*"
    }]
  })
}
