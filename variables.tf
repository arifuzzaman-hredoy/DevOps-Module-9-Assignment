variable "aws_region" {
  description = "AWS region for every resource. The operator account's SCP denies ap-southeast-1, so ap-southeast-2 is used."
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  type    = string
  default = "bazarbd"
}

variable "environment" {
  type    = string
  default = "module9"
}

variable "owner" {
  type    = string
  default = "arifuzzaman-hredoy"
}

variable "vpc_cidr" {
  type    = string
  default = "10.90.0.0/16"
}

variable "availability_zones" {
  type    = list(string)
  default = ["ap-southeast-2a", "ap-southeast-2b"]
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.90.0.0/24", "10.90.1.0/24"]
}

variable "app_subnet_cidrs" {
  type    = list(string)
  default = ["10.90.10.0/24", "10.90.11.0/24"]
}

variable "db_subnet_cidrs" {
  type    = list(string)
  default = ["10.90.20.0/24", "10.90.21.0/24"]
}

variable "ssh_ingress_cidr" {
  description = "Operator public IP /32 allowed to SSH to the Golden-AMI builder only. Refresh with: curl -s https://api.ipify.org"
  type        = string
  default     = "223.25.252.152/32"
}

variable "app_port" {
  description = "Port the Rust backend listens on (Module 4 hardcoded 0.0.0.0:3000)."
  type        = number
  default     = 3000
}

variable "db_port" {
  type    = number
  default = 5432
}

variable "instance_type" {
  description = "Backend ASG instance type. Must be Free Tier eligible on this account (t3.small verified eligible via describe-instance-types; c6i.large is rejected)."
  type        = string
  default     = "t3.small"
}

variable "builder_instance_type" {
  description = "Golden-AMI builder instance type (Free Tier eligible t3.small; builder also adds a 4GiB swapfile before cargo build)."
  type        = string
  default     = "t3.small"
}

variable "golden_ami_id" {
  description = "Empty = builder mode (single EC2 that becomes the Golden AMI). Set to the created AMI id (ami-...) = ASG mode."
  type        = string
  default     = ""
}

variable "codestar_connection_arn" {
  description = "ARN of the AVAILABLE GitHub CodeStar/CodeConnection. Empty = pipeline resources are skipped."
  type        = string
  default     = ""
}

variable "github_repository" {
  description = "owner/repo for the CodePipeline GitHub source. Operator login is arifuzzaman-hredoy."
  type        = string
  default     = "arifuzzaman-hredoy/DevOps-Module-9-Assignment"
}

variable "github_branch" {
  type    = string
  default = "main"
}

variable "asg_min_size" {
  type    = number
  default = 2
}

variable "asg_desired_capacity" {
  type    = number
  default = 2
}

variable "asg_max_size" {
  type    = number
  default = 4
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "db_multi_az" {
  description = "Keep false for this ephemeral assignment stack (single AZ, destroyed afterwards)."
  type        = bool
  default     = false
}

variable "codebuild_image" {
  description = "CodeBuild container image. The backend needs Rust >= 1.85 (edition 2024); the floating 1-slim tag tracks the current stable."
  type        = string
  default     = "rust:1-slim-bookworm"
}

variable "codedeploy_config" {
  description = "CodeDeploy predefined config. OneAtATime updates one backend instance at a time so the ALB always has a healthy target (zero downtime)."
  type        = string
  default     = "CodeDeployDefault.OneAtATime"
}
