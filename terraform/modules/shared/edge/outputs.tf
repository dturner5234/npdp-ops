output "name_prefix" {
  value = local.name_prefix
}

output "alb_name" {
  value = local.alb_name
}

output "edge_certificate_arn" {
  value = local.edge_certificate_arn
}

output "alb_arn" {
  value = aws_lb.this.arn
}

output "alb_dns_name" {
  value = aws_lb.this.dns_name
}

output "alb_security_group_id" {
  value = aws_security_group.alb.id
}

output "http_listener_arn" {
  value = aws_lb_listener.http.arn
}

output "https_listener_arn" {
  value = try(aws_lb_listener.https[0].arn, null)
}

output "hosted_zone_id" {
  value = try(aws_route53_zone.private_edge[0].zone_id, null)
}

output "application_hostname" {
  value = var.domain.application_hostname
}
