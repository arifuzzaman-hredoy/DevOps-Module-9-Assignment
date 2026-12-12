output "db_instance_id" {
  description = "RDS instance identifier."
  value       = aws_db_instance.this.identifier
}

output "db_instance_arn" {
  description = "ARN of the RDS instance."
  value       = aws_db_instance.this.arn
}

output "db_endpoint" {
  description = "Connection endpoint in host:port form."
  value       = aws_db_instance.this.endpoint
}

output "db_address" {
  description = "Database hostname (no port)."
  value       = aws_db_instance.this.address
}

output "db_port" {
  description = "Database port."
  value       = aws_db_instance.this.port
}

output "db_name" {
  description = "Application database name."
  value       = aws_db_instance.this.db_name
}

output "db_username" {
  description = "Master username."
  value       = aws_db_instance.this.username
}

output "db_password" {
  description = "Generated master password (sensitive; also stored in SSM)."
  value       = random_password.db.result
  sensitive   = true
}

output "db_secret_parameter_name" {
  description = "SSM Parameter Store name holding the password as a SecureString."
  value       = aws_ssm_parameter.db_password.name
}

output "db_secret_parameter_arn" {
  description = "ARN of the SSM SecureString parameter."
  value       = aws_ssm_parameter.db_password.arn
}

output "db_subnet_group_name" {
  description = "Name of the DB subnet group."
  value       = aws_db_subnet_group.this.name
}
