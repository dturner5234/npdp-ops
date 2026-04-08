output "name_prefix" {
  value = local.name_prefix
}

output "cluster_identifier" {
  value = var.database.cluster_identifier
}

output "cluster_endpoint" {
  value = aws_rds_cluster.this.endpoint
}

output "cluster_reader_endpoint" {
  value = aws_rds_cluster.this.reader_endpoint
}

output "cluster_port" {
  value = var.database.port
}

output "security_group_id" {
  value = aws_security_group.database.id
}

output "secret_arn" {
  value = aws_secretsmanager_secret.database.arn
}

output "database_name" {
  value = local.database_name
}

output "vpc_id" {
  value = var.network.vpc_id
}

output "private_subnet_ids" {
  value = var.network.private_subnet_ids
}
