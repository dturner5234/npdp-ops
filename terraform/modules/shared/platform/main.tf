locals {
  name_prefix      = "${var.project}-${var.env}"
  ecs_cluster_name = "${local.name_prefix}-ecs"
  shared_log_group = "/aws/ecs/${local.name_prefix}"
  endpoint_sg_name = "${local.name_prefix}-vpce-sg"
  data_bucket_name = "${local.name_prefix}-data-${data.aws_caller_identity.current.account_id}-${var.region}"
}

data "aws_vpc" "this" {
  id = var.network.vpc_id
}

data "aws_caller_identity" "current" {}

resource "aws_ecs_cluster" "this" {
  name = local.ecs_cluster_name

  tags = merge(var.tags, {
    Name    = local.ecs_cluster_name
    service = "shared"
  })
}

resource "aws_cloudwatch_log_group" "shared" {
  name              = local.shared_log_group
  retention_in_days = 30

  tags = merge(var.tags, {
    Name    = local.shared_log_group
    service = "shared"
  })
}

resource "aws_s3_bucket" "data" {
  bucket = local.data_bucket_name

  tags = merge(var.tags, {
    Name    = "${local.name_prefix}-data"
    service = "shared"
  })
}

resource "aws_s3_bucket_public_access_block" "data" {
  bucket = aws_s3_bucket.data.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data" {
  bucket = aws_s3_bucket.data.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "data" {
  bucket = aws_s3_bucket.data.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_security_group" "interface_endpoints" {
  name        = local.endpoint_sg_name
  description = "Security group for private VPC interface endpoints."
  vpc_id      = var.network.vpc_id

  tags = merge(var.tags, {
    Name    = local.endpoint_sg_name
    service = "network"
  })
}

resource "aws_vpc_security_group_ingress_rule" "interface_endpoints_https" {
  security_group_id = aws_security_group.interface_endpoints.id
  cidr_ipv4         = data.aws_vpc.this.cidr_block
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Allow workloads in the VPC to reach private interface endpoints over HTTPS."
}

resource "aws_vpc_security_group_egress_rule" "interface_endpoints_all" {
  security_group_id = aws_security_group.interface_endpoints.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow interface endpoints to respond to VPC workloads."
}

resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = var.network.vpc_id
  service_name        = "com.amazonaws.${var.region}.ecr.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.network.private_subnet_ids
  private_dns_enabled = true
  security_group_ids  = [aws_security_group.interface_endpoints.id]

  tags = merge(var.tags, {
    Name    = "${local.name_prefix}-ecr-api-vpce"
    service = "network"
  })
}

resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id              = var.network.vpc_id
  service_name        = "com.amazonaws.${var.region}.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.network.private_subnet_ids
  private_dns_enabled = true
  security_group_ids  = [aws_security_group.interface_endpoints.id]

  tags = merge(var.tags, {
    Name    = "${local.name_prefix}-ecr-dkr-vpce"
    service = "network"
  })
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id              = var.network.vpc_id
  service_name        = "com.amazonaws.${var.region}.logs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.network.private_subnet_ids
  private_dns_enabled = true
  security_group_ids  = [aws_security_group.interface_endpoints.id]

  tags = merge(var.tags, {
    Name    = "${local.name_prefix}-logs-vpce"
    service = "network"
  })
}

resource "aws_vpc_security_group_ingress_rule" "shared_secretsmanager_https" {
  count = var.network.existing_secretsmanager_endpoint_security_group_id != "" ? 1 : 0

  security_group_id = var.network.existing_secretsmanager_endpoint_security_group_id
  cidr_ipv4         = data.aws_vpc.this.cidr_block
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Allow workloads in the VPC to reach the shared Secrets Manager endpoint over HTTPS."
}
