# Task 3 - Launch Template from the Golden AMI + Backend ASG (ELB health
# checks, CPU target-tracking) attached to the ALB target group.
# Active only in ASG mode (var.golden_ami_id set).

resource "aws_launch_template" "backend" {
  count = local.asg_mode ? 1 : 0

  name_prefix   = "${local.name}-backend-"
  description   = "BazarBD backend from Golden AMI ${var.golden_ami_id} (Module 9 Task 3)"
  image_id      = var.golden_ami_id
  instance_type = var.instance_type

  iam_instance_profile {
    name = aws_iam_instance_profile.instance.name
  }

  vpc_security_group_ids = [module.security.app_security_group_id]

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      # Must be >= Golden AMI snapshot size (builder root is 30GiB).
      volume_size           = 30
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  # First-boot only: rebuilds /etc/bazarbd/backend.env (SSM DB password +
  # IMDS identity) because secrets are deliberately NOT baked into the AMI.
  user_data = base64encode(templatefile("${path.root}/userdata/asg-instance.sh.tpl", {
    aws_region                 = var.aws_region
    db_host                    = module.rds.db_address
    db_port                    = module.rds.db_port
    db_name                    = module.rds.db_name
    db_username                = module.rds.db_username
    db_password_parameter_name = module.rds.db_secret_parameter_name
    target_group_arn           = module.alb.target_group_arn
  }))

  tag_specifications {
    resource_type = "instance"
    tags = merge(local.common_tags, {
      Name = "${local.name}-backend"
      Tier = "app"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(local.common_tags, {
      Name = "${local.name}-backend"
      Tier = "app"
    })
  }

  tags = local.common_tags
}

resource "aws_autoscaling_group" "backend" {
  count = local.asg_mode ? 1 : 0

  name                = "${local.name}-backend-asg"
  vpc_zone_identifier = module.vpc.app_subnet_ids # private subnets, 2 AZs

  min_size         = var.asg_min_size
  desired_capacity = var.asg_desired_capacity
  max_size         = var.asg_max_size

  # ELB (target-group) health checks: the ASG replaces an instance whose
  # *application* is dead, not merely whose EC2 status checks pass.
  # Grace period covers Rust startup + sqlx migrations on a fresh instance.
  health_check_type         = "ELB"
  health_check_grace_period = 300
  default_cooldown          = 60
  termination_policies      = ["OldestLaunchTemplate", "Default"]

  launch_template {
    id      = aws_launch_template.backend[0].id
    version = aws_launch_template.backend[0].latest_version
  }

  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name = "${local.name}-backend"
      Tier = "app"
    })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    ignore_changes = [tag]
  }
}

# Attach the ASG to the target group separately. The Module 8 stack found
# this operator account's SCP can deny the Auto Scaling service-linked
# role's ELB validation when the TG is passed inline at ASG creation;
# aws_autoscaling_attachment registers the same target group successfully.
resource "aws_autoscaling_attachment" "backend" {
  count = local.asg_mode ? 1 : 0

  autoscaling_group_name = aws_autoscaling_group.backend[0].id
  lb_target_group_arn    = module.alb.target_group_arn
}

# CPU target-tracking: keeps average ASG CPU near 50% (Task 3 / Task 5).
resource "aws_autoscaling_policy" "cpu_target_tracking" {
  count = local.asg_mode ? 1 : 0

  name                      = "${local.name}-cpu-target-tracking"
  policy_type               = "TargetTrackingScaling"
  autoscaling_group_name    = aws_autoscaling_group.backend[0].name
  estimated_instance_warmup = 120

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50.0
  }
}
