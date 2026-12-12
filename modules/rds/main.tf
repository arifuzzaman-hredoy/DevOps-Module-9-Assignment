locals {
  tags = merge(var.tags, {
    Module = "rds"
  })
}

# The password is generated at apply time, stored only in encrypted remote
# state and in SSM Parameter Store as a SecureString. It never appears in a
# committed file.
resource "random_password" "db" {
  length           = 24
  special          = false
  override_special = ""
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
}

resource "aws_ssm_parameter" "db_password" {
  name        = var.ssm_parameter_name
  description = "Master password for the ${var.name} PostgreSQL instance"
  type        = "SecureString"
  value       = random_password.db.result

  tags = merge(local.tags, {
    Name = "${var.name}-db-password"
  })
}

resource "aws_db_subnet_group" "this" {
  name        = "${var.name}-db-subnets"
  description = "Private database subnets for ${var.name}"
  subnet_ids  = var.db_subnet_ids

  tags = merge(local.tags, {
    Name = "${var.name}-db-subnet-group"
  })
}

resource "aws_db_instance" "this" {
  identifier = "${var.name}-postgres"

  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  db_name  = var.database_name
  username = var.master_username
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  multi_az                = var.multi_az
  backup_retention_period = var.backup_retention_period
  backup_window           = "18:00-19:00"
  maintenance_window      = "sun:19:00-sun:20:00"

  auto_minor_version_upgrade  = true
  allow_major_version_upgrade = false
  apply_immediately           = true

  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = true
  final_snapshot_identifier = null

  performance_insights_enabled = false
  monitoring_interval          = 0

  tags = merge(local.tags, {
    Name = "${var.name}-postgres"
    Tier = "db"
  })
}
