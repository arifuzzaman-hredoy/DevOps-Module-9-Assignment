output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "alb_url" {
  value = "http://${module.alb.alb_dns_name}"
}

output "api_version_url" {
  value = "http://${module.alb.alb_dns_name}/api/version"
}

output "health_url" {
  value = "http://${module.alb.alb_dns_name}/health"
}

output "target_group_arn" {
  value = module.alb.target_group_arn
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "db_address" {
  value = module.rds.db_address
}

output "db_secret_parameter_name" {
  value = module.rds.db_secret_parameter_name
}

# --- Builder mode (golden_ami_id == "") ---
output "builder_public_ip" {
  value = var.golden_ami_id == "" ? aws_instance.builder[0].public_ip : null
}

output "builder_instance_id" {
  value = var.golden_ami_id == "" ? aws_instance.builder[0].id : null
}

output "builder_ssh_command" {
  value = var.golden_ami_id == "" ? "ssh -i keys/bazarbd-builder.pem ec2-user@${aws_instance.builder[0].public_ip}" : null
}

# --- ASG mode ---
output "asg_name" {
  value = var.golden_ami_id != "" ? aws_autoscaling_group.backend[0].name : null
}

output "golden_ami_id_in_use" {
  value = var.golden_ami_id != "" ? var.golden_ami_id : null
}

# --- GitHub connection (created once, authorised in the AWS console) ---
output "github_connection_arn" {
  value = aws_codestarconnections_connection.github.arn
}

output "github_connection_status" {
  # Provider v6 does not export status; check with:
  # aws codestar-connections list-connections --query "Connections[].ConnectionStatus"
  value = "see aws codestar-connections list-connections (PENDING until authorised in console)"
}

output "pipeline_name" {
  value = var.codestar_connection_arn != "" ? aws_codepipeline.bazarbd[0].name : null
}
