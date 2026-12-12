variable "name" {
  description = "Prefix used for the database resources."
  type        = string
}

variable "db_subnet_ids" {
  description = "Private database subnet IDs for the DB subnet group (at least two AZs)."
  type        = list(string)

  validation {
    condition     = length(var.db_subnet_ids) >= 2
    error_message = "A DB subnet group needs at least two subnets in different AZs."
  }
}

variable "security_group_ids" {
  description = "Security groups applied to the database."
  type        = list(string)
}

variable "instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t3.micro"

  validation {
    condition     = can(regex("^db\\.[a-z0-9]+\\.[a-z0-9]+$", var.instance_class))
    error_message = "instance_class must look like db.t3.micro."
  }
}

variable "engine_version" {
  description = "PostgreSQL engine version. A major version lets RDS pick the latest minor release."
  type        = string
  default     = "16"
}

variable "database_name" {
  description = "Name of the application database."
  type        = string
  default     = "appdb"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,62}$", var.database_name))
    error_message = "database_name must start with a lowercase letter and contain only lowercase letters, digits and underscores."
  }
}

variable "master_username" {
  description = "Master username for the database."
  type        = string
  default     = "appuser"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,62}$", var.master_username)) && var.master_username != "postgres"
    error_message = "master_username must be alphanumeric, start with a letter and must not be the reserved name postgres."
  }
}

variable "allocated_storage" {
  description = "Allocated storage in GiB."
  type        = number
  default     = 20
}

variable "max_allocated_storage" {
  description = "Upper limit for storage autoscaling in GiB."
  type        = number
  default     = 100
}

variable "multi_az" {
  description = "Deploy a Multi-AZ standby instance."
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Automated backup retention in days (0 disables backups)."
  type        = number
  default     = 1
}

variable "deletion_protection" {
  description = "Enable RDS deletion protection. Keep this false in ephemeral environments so destroy works."
  type        = bool
  default     = false
}

variable "ssm_parameter_name" {
  description = "SSM Parameter Store name that receives the generated master password as a SecureString."
  type        = string
}

variable "tags" {
  description = "Additional tags merged into every resource."
  type        = map(string)
  default     = {}
}
