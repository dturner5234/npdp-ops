output "name_prefix" {
  value = local.name_prefix
}

output "ecs_cluster_name" {
  value = local.ecs_cluster_name
}

output "ecs_cluster_arn" {
  value = aws_ecs_cluster.this.arn
}

output "log_group_name" {
  value = aws_cloudwatch_log_group.shared.name
}
