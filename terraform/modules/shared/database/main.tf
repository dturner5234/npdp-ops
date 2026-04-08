locals {
  name_prefix          = "${var.project}-${var.env}"
  subnet_group_name    = var.database.cluster_identifier
  parameter_group_name = var.database.cluster_identifier
  security_group_name  = "${local.name_prefix}-postgres-sg"
  secret_name          = "${local.name_prefix}-postgres"
  database_name        = var.database.database_name
}

resource "random_password" "master_password" {
  length  = 32
  special = false
}

resource "aws_security_group" "database" {
  name        = local.security_group_name
  description = "Security group for the ${var.database.cluster_identifier} Aurora PostgreSQL cluster."
  vpc_id      = var.network.vpc_id

  tags = merge(var.tags, {
    Name    = local.security_group_name
    service = "database"
  })
}

resource "aws_vpc_security_group_egress_rule" "database_all" {
  security_group_id = aws_security_group.database.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow the database security group to reach allowed destinations."
}

resource "aws_vpc_security_group_ingress_rule" "database_from_allowed_cidrs" {
  for_each = toset(var.network.allowed_postgres_cidr_blocks)

  security_group_id = aws_security_group.database.id
  cidr_ipv4         = each.value
  from_port         = var.database.port
  to_port           = var.database.port
  ip_protocol       = "tcp"
  description       = "Allow direct PostgreSQL access from approved private-network ranges."
}

resource "aws_db_subnet_group" "this" {
  name       = local.subnet_group_name
  subnet_ids = var.network.private_subnet_ids

  tags = merge(var.tags, {
    Name    = local.subnet_group_name
    service = "database"
  })
}

resource "aws_rds_cluster_parameter_group" "this" {
  family = "aurora-postgresql16"
  name   = local.parameter_group_name

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  tags = merge(var.tags, {
    Name    = local.parameter_group_name
    service = "database"
  })
}

resource "aws_rds_cluster" "this" {
  cluster_identifier              = var.database.cluster_identifier
  engine                          = "aurora-postgresql"
  engine_version                  = var.database.engine_version
  master_username                 = var.database.master_username
  master_password                 = random_password.master_password.result
  database_name                   = local.database_name
  db_subnet_group_name            = aws_db_subnet_group.this.name
  vpc_security_group_ids          = [aws_security_group.database.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.this.name
  port                            = var.database.port
  storage_encrypted               = true
  skip_final_snapshot             = true
  backup_retention_period         = 7
  deletion_protection             = false
  apply_immediately               = true

  tags = merge(var.tags, {
    Name    = var.database.cluster_identifier
    service = "database"
  })
}

resource "aws_rds_cluster_instance" "this" {
  count = var.database.instance_count

  identifier         = "${var.database.cluster_identifier}-${count.index + 1}"
  cluster_identifier = aws_rds_cluster.this.id
  instance_class     = var.database.instance_class
  engine             = aws_rds_cluster.this.engine
  engine_version     = aws_rds_cluster.this.engine_version
  apply_immediately  = true

  tags = merge(var.tags, {
    Name    = "${var.database.cluster_identifier}-${count.index + 1}"
    service = "database"
  })
}

resource "aws_secretsmanager_secret" "database" {
  name = local.secret_name

  tags = merge(var.tags, {
    Name    = local.secret_name
    service = "database"
  })
}

resource "aws_secretsmanager_secret_version" "database" {
  secret_id = aws_secretsmanager_secret.database.id

  secret_string = jsonencode({
    engine       = "postgres"
    host         = aws_rds_cluster.this.endpoint
    reader_host  = aws_rds_cluster.this.reader_endpoint
    port         = var.database.port
    username     = var.database.master_username
    password     = random_password.master_password.result
    database     = local.database_name
    postgres_url = "postgresql://${var.database.master_username}:${random_password.master_password.result}@${aws_rds_cluster.this.endpoint}:${var.database.port}/${local.database_name}?sslmode=require"
    jdbc_url     = "jdbc:postgresql://${aws_rds_cluster.this.endpoint}:${var.database.port}/${local.database_name}?sslmode=require"
  })
}
