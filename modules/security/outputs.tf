output "alb_security_group_id" {
  description = "Security group attached to the Application Load Balancer."
  value       = aws_security_group.alb.id
}

output "bastion_security_group_id" {
  description = "Security group attached to the bastion host."
  value       = aws_security_group.bastion.id
}

output "app_security_group_id" {
  description = "Security group attached to the application instances."
  value       = aws_security_group.app.id
}

output "db_security_group_id" {
  description = "Security group attached to the database."
  value       = aws_security_group.db.id
}
