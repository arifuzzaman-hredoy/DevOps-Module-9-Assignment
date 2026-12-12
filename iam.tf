# EC2 instance role shared by the Golden-AMI builder and every ASG instance.
# The running app needs exactly two things from IAM at boot/deploy time:
#   1. read the DB password SecureString from SSM (written to /etc/bazarbd/backend.env by user_data)
#   2. let the CodeDeploy agent download revision bundles from S3
# Session Manager core policy is attached so instances can be inspected
# without opening SSH to the private ASG tier.

data "aws_iam_policy_document" "instance_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = "${local.name}-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.instance_assume.json
  tags               = local.common_tags
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "instance" {
  statement {
    sid     = "ReadDbPassword"
    actions = ["ssm:GetParameter"]
    resources = [
      module.rds.db_secret_parameter_arn,
    ]
  }

  statement {
    sid       = "DecryptDbPassword"
    actions   = ["kms:Decrypt"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.aws_region}.amazonaws.com"]
    }
  }

  statement {
    # Zero-downtime deployment hooks (deploy/scripts/stop-service.sh /
    # start-service.sh): drain this instance from the target group BEFORE
    # stopping the app, and register it back only after it is healthy.
    sid = "AlBTargetDeregisterRegister"
    actions = [
      "elbv2:DeregisterTargets",
      "elbv2:RegisterTargets",
      "elbv2:DescribeTargetHealth",
      "elbv2:DescribeTargetGroups",
      "elbv2:ListTargetGroups",
      "autoscaling:DescribeAutoScalingGroups",
    ]
    resources = ["*"]
  }

  statement {
    sid = "ReadCodeDeployBundles"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::aws-codedeploy-${var.aws_region}.amazonaws.com",
      "arn:aws:s3:::aws-codedeploy-${var.aws_region}.amazonaws.com/*",
      "arn:aws:s3:::${local.name}-pipeline-artifacts-*",
      "arn:aws:s3:::${local.name}-pipeline-artifacts-*/*",
    ]
  }
}

resource "aws_iam_role_policy" "instance" {
  name   = "${local.name}-ec2-inline"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.instance.json
}

resource "aws_iam_instance_profile" "instance" {
  name = "${local.name}-ec2-profile"
  role = aws_iam_role.instance.name
  tags = local.common_tags
}
