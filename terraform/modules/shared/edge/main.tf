locals {
  name_prefix             = "${var.project}-${var.env}"
  alb_name                = "${local.name_prefix}-alb"
  https_enabled           = var.tls.enable_https
  edge_certificate_arn    = var.tls.certificate_arn != "" ? var.tls.certificate_arn : try(aws_acm_certificate.private_edge[0].arn, "")
  private_zone_name       = var.tls.private_zone_name
  creates_private_cert_ca = var.tls.create_private_certificates
  alb_security_group_name = "${local.name_prefix}-alb-sg"
  alb_subnet_ids          = var.network.alb_internal ? var.network.private_subnet_ids : var.network.public_subnet_ids
}

data "aws_partition" "current" {}

resource "aws_acmpca_certificate_authority" "private_edge" {
  count = local.creates_private_cert_ca ? 1 : 0

  type                            = "ROOT"
  usage_mode                      = "GENERAL_PURPOSE"
  permanent_deletion_time_in_days = 7

  certificate_authority_configuration {
    key_algorithm     = "RSA_2048"
    signing_algorithm = "SHA256WITHRSA"

    subject {
      common_name         = var.tls.private_certificate_subject.common_name
      organization        = var.tls.private_certificate_subject.organization
      organizational_unit = var.tls.private_certificate_subject.organizational_unit
      country             = var.tls.private_certificate_subject.country
      state               = var.tls.private_certificate_subject.state
      locality            = var.tls.private_certificate_subject.locality
    }
  }

  tags = merge(var.tags, {
    Name    = "${local.name_prefix}-edge-private-ca"
    service = "network"
  })
}

resource "aws_acmpca_certificate" "private_edge_root" {
  count = local.creates_private_cert_ca ? 1 : 0

  certificate_authority_arn   = aws_acmpca_certificate_authority.private_edge[0].arn
  certificate_signing_request = aws_acmpca_certificate_authority.private_edge[0].certificate_signing_request
  signing_algorithm           = "SHA256WITHRSA"
  template_arn                = "arn:${data.aws_partition.current.partition}:acm-pca:::template/RootCACertificate/V1"

  validity {
    type  = "YEARS"
    value = 10
  }
}

resource "aws_acmpca_certificate_authority_certificate" "private_edge_root" {
  count = local.creates_private_cert_ca ? 1 : 0

  certificate_authority_arn = aws_acmpca_certificate_authority.private_edge[0].arn
  certificate               = aws_acmpca_certificate.private_edge_root[0].certificate
  certificate_chain         = aws_acmpca_certificate.private_edge_root[0].certificate_chain
}

resource "aws_acm_certificate" "private_edge" {
  count = local.creates_private_cert_ca ? 1 : 0

  domain_name               = var.tls.private_certificate_subject.common_name
  subject_alternative_names = local.private_zone_name != "" ? ["*.${local.private_zone_name}"] : []
  certificate_authority_arn = aws_acmpca_certificate_authority.private_edge[0].arn

  options {
    certificate_transparency_logging_preference = "DISABLED"
  }

  tags = merge(var.tags, {
    Name    = "${local.name_prefix}-private-certificate"
    service = "network"
  })

  depends_on = [
    aws_acmpca_certificate_authority_certificate.private_edge_root
  ]
}

resource "aws_security_group" "alb" {
  name        = local.alb_security_group_name
  description = "Security group for the ${local.alb_name} application load balancer."
  vpc_id      = var.network.vpc_id

  tags = merge(var.tags, {
    Name    = local.alb_security_group_name
    service = "network"
  })
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "Allow HTTP traffic to the application load balancer."
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  count = local.https_enabled ? 1 : 0

  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Allow HTTPS traffic to the application load balancer."
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow the application load balancer to reach registered targets."
}

resource "aws_lb" "this" {
  name               = local.alb_name
  internal           = var.network.alb_internal
  load_balancer_type = "application"
  subnets            = local.alb_subnet_ids
  security_groups    = [aws_security_group.alb.id]

  tags = merge(var.tags, {
    Name    = local.alb_name
    service = "network"
  })
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = local.https_enabled ? "redirect" : "fixed-response"

    dynamic "redirect" {
      for_each = local.https_enabled ? [1] : []

      content {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }

    dynamic "fixed_response" {
      for_each = local.https_enabled ? [] : [1]

      content {
        content_type = "text/plain"
        message_body = "Route not configured."
        status_code  = "404"
      }
    }
  }
}

resource "aws_lb_listener" "https" {
  count = local.https_enabled ? 1 : 0

  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  certificate_arn   = local.edge_certificate_arn
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Route not configured."
      status_code  = "404"
    }
  }
}

resource "aws_route53_zone" "private_edge" {
  count = var.domain.create_private_zone ? 1 : 0

  name = var.domain.zone_name

  vpc {
    vpc_id = var.network.vpc_id
  }

  tags = merge(var.tags, {
    Name    = var.domain.zone_name
    service = "network"
  })
}

resource "aws_route53_record" "application_alias" {
  count = var.domain.create_private_zone ? 1 : 0

  zone_id = aws_route53_zone.private_edge[0].zone_id
  name    = var.domain.application_hostname
  type    = "A"

  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = true
  }
}
