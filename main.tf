# Module 9 root stack.
#
# Lineage (per the brief: extend the existing codebase, do not start over):
#   * app/backend + app/frontend  = Module 4 "nexora" three-tier app, copied
#     and extended (new /api/version, /api/instance, /api/stress endpoints).
#   * modules/{vpc,security,alb,rds} = the Terraform modules built for
#     Modules 7/8 from the Module 4 architecture, copied unchanged except
#     the ALB health-check tuning noted in modules/alb/main.tf.
#   * builder.tf / asg.tf / cicd.tf = new in Module 9 (Golden AMI builder,
#     Launch Template + ASG + scaling policy, CodePipeline/CodeBuild/CodeDeploy).

locals {
  name = "${var.project_name}-${var.environment}" # bazarbd-module9

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "Terraform"
    Repository  = "DevOps-Module-9-Assignment"
    Assignment  = "Ostad-Module-9"
  }

  builder_mode = var.golden_ami_id == ""
  asg_mode     = var.golden_ami_id != ""
  # Pipeline also needs the ASG to exist, so supplying the connection ARN
  # early (Stage A) only takes effect once Stage B sets golden_ami_id.
  cicd_mode = var.codestar_connection_arn != "" && var.golden_ami_id != ""

  db_secret_name = "/${local.name}/db/password"
}

# ---------------------------------------------------------------- network ----
module "vpc" {
  source = "./modules/vpc"

  name                = local.name
  cidr_block          = var.vpc_cidr
  availability_zones  = var.availability_zones
  public_subnet_cidrs = var.public_subnet_cidrs
  app_subnet_cidrs    = var.app_subnet_cidrs
  db_subnet_cidrs     = var.db_subnet_cidrs
  nat_gateway_per_az  = true
  tags                = local.common_tags
}

# -------------------------------------------------------------- security -----
module "security" {
  source = "./modules/security"

  name             = local.name
  vpc_id           = module.vpc.vpc_id
  vpc_cidr_block   = module.vpc.vpc_cidr_block
  ssh_ingress_cidr = var.ssh_ingress_cidr
  app_port         = var.app_port
  db_port          = var.db_port
  tags             = local.common_tags
}

# ----------------------------------------------------------- load balancer ---
module "alb" {
  source = "./modules/alb"

  name               = local.name
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  security_group_ids = [module.security.alb_security_group_id]
  app_port           = var.app_port
  health_check_path  = "/health"
  certificate_arn    = ""
  tags               = local.common_tags
}

# ---------------------------------------------------------------- database ---
module "rds" {
  source = "./modules/rds"

  name               = local.name
  db_subnet_ids      = module.vpc.db_subnet_ids
  security_group_ids = [module.security.db_security_group_id]
  instance_class     = var.db_instance_class
  engine_version     = "16"
  database_name      = "bazarbd"
  master_username    = "bazarapp"
  multi_az           = var.db_multi_az
  ssm_parameter_name = local.db_secret_name
  tags               = local.common_tags
}

# Base OS image for the Golden-AMI builder (ASG instances come from the
# Golden AMI itself, not from this data source).
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-6.1-x86_64"
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
