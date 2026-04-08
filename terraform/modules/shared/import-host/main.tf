locals {
  name_prefix           = "${var.project}-${var.env}"
  instance_name         = var.import_host.host_name != "" ? var.import_host.host_name : "${local.name_prefix}-import-host"
  security_group_name   = "${local.name_prefix}-import-host-sg"
  role_name             = "${local.name_prefix}-import-host-role"
  profile_name          = "${local.name_prefix}-import-host-profile"
  subnet_id             = var.network.private_subnet_ids[0]
  ssh_cidr_blocks       = toset(var.import_host.ssh_cidr_blocks)
  docker_data_directory = var.import_host.docker_data_directory
}

data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

data "aws_iam_policy_document" "database_secret_read" {
  count = length(var.database_secret_arns) == 0 ? 0 : 1

  statement {
    effect = "Allow"

    actions = [
      "secretsmanager:GetSecretValue",
    ]

    resources = var.database_secret_arns
  }
}

resource "aws_security_group" "this" {
  name        = local.security_group_name
  description = "Security group for the NPDP sandbox import host."
  vpc_id      = var.network.vpc_id

  tags = merge(var.tags, {
    Name    = local.security_group_name
    service = "shared"
  })
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Allow the import host to reach the network services it needs."
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  for_each = local.ssh_cidr_blocks

  security_group_id = aws_security_group.this.id
  cidr_ipv4         = each.value
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
  description       = "Allow SSH access to the import host from an approved network range."
}

resource "aws_iam_role" "this" {
  name               = local.role_name
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = merge(var.tags, {
    Name    = local.role_name
    service = "shared"
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws-us-gov:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "ecr_read" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws-us-gov:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_iam_role_policy" "database_secret_read" {
  count = length(var.database_secret_arns) == 0 ? 0 : 1

  name   = "${local.role_name}-database-secret-read"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.database_secret_read[0].json
}

resource "aws_iam_instance_profile" "this" {
  name = local.profile_name
  role = aws_iam_role.this.name

  tags = merge(var.tags, {
    Name    = local.profile_name
    service = "shared"
  })
}

resource "aws_instance" "this" {
  ami                         = data.aws_ami.amazon_linux_2023.id
  instance_type               = var.import_host.instance_type
  subnet_id                   = local.subnet_id
  vpc_security_group_ids      = [aws_security_group.this.id]
  associate_public_ip_address = var.import_host.associate_public_ip_address
  iam_instance_profile        = aws_iam_instance_profile.this.name
  user_data_replace_on_change = true
  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    docker_data_directory = local.docker_data_directory
  })
  key_name = var.import_host.key_name != "" ? var.import_host.key_name : null

  root_block_device {
    volume_size           = var.import_host.root_volume_size_gib
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    instance_metadata_tags      = "enabled"
    http_put_response_hop_limit = 2
  }

  tags = merge(var.tags, {
    Name    = local.instance_name
    service = "shared"
  })
}
