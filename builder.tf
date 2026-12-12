# Task 2 - Golden AMI builder.
# Exists only while var.golden_ami_id == "". user_data builds the backend
# from the public GitHub repo, verifies the API, and the operator then
# runs scripts/prepare-golden-ami.sh on it and snapshots it with
# `aws ec2 create-image`. Setting golden_ami_id removes this instance
# (count -> 0) and switches the stack to ASG mode (see asg.tf).

resource "tls_private_key" "builder" {
  count = local.builder_mode ? 1 : 0

  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "builder" {
  count = local.builder_mode ? 1 : 0

  key_name   = "${local.name}-builder-key"
  public_key = tls_private_key.builder[0].public_key_openssh
  tags       = local.common_tags
}

resource "local_file" "builder_key" {
  count = local.builder_mode ? 1 : 0

  content         = tls_private_key.builder[0].private_key_pem
  filename        = "${path.root}/keys/bazarbd-builder.pem"
  file_permission = "0600"
}

resource "aws_security_group" "builder" {
  count = local.builder_mode ? 1 : 0

  name        = "${local.name}-builder-sg"
  description = "Golden-AMI builder: SSH + app port from operator IP only"
  vpc_id      = module.vpc.vpc_id

  tags = merge(local.common_tags, {
    Name = "${local.name}-builder-sg"
  })
}

resource "aws_vpc_security_group_ingress_rule" "builder_ssh" {
  count = local.builder_mode ? 1 : 0

  security_group_id = aws_security_group.builder[0].id
  description       = "SSH from operator public IP only"
  cidr_ipv4         = var.ssh_ingress_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "builder_app" {
  count = local.builder_mode ? 1 : 0

  security_group_id = aws_security_group.builder[0].id
  description       = "Direct API verification from operator public IP only"
  cidr_ipv4         = var.ssh_ingress_cidr
  from_port         = var.app_port
  to_port           = var.app_port
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "builder_all" {
  count = local.builder_mode ? 1 : 0

  security_group_id = aws_security_group.builder[0].id
  description       = "Package/source downloads and AWS APIs"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = -1
  to_port           = -1
  ip_protocol       = "-1"
}

# The builder must reach RDS to verify migrations + /ready. The security
# module only allows the app SG, so add the builder SG as a second source.
resource "aws_vpc_security_group_ingress_rule" "db_from_builder" {
  count = local.builder_mode ? 1 : 0

  security_group_id            = module.security.db_security_group_id
  description                  = "PostgreSQL from the Golden-AMI builder (builder mode only)"
  referenced_security_group_id = aws_security_group.builder[0].id
  from_port                    = var.db_port
  to_port                      = var.db_port
  ip_protocol                  = "tcp"
}

resource "aws_instance" "builder" {
  count = local.builder_mode ? 1 : 0

  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = var.builder_instance_type
  subnet_id                   = module.vpc.public_subnet_ids[0]
  key_name                    = aws_key_pair.builder[0].key_name
  vpc_security_group_ids      = [aws_security_group.builder[0].id]
  iam_instance_profile        = aws_iam_instance_profile.instance.name
  associate_public_ip_address = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.root}/userdata/builder.sh.tpl", {
    aws_region                 = var.aws_region
    github_repository          = var.github_repository
    github_branch              = var.github_branch
    db_host                    = module.rds.db_address
    db_port                    = module.rds.db_port
    db_name                    = module.rds.db_name
    db_username                = module.rds.db_username
    db_password_parameter_name = module.rds.db_secret_parameter_name
  })

  tags = merge(local.common_tags, {
    Name    = "${local.name}-golden-builder"
    Purpose = "golden-ami-builder"
  })
}
