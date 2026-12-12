# Task 6 - CodePipeline: GitHub -> CodeBuild -> CodeDeploy (Backend ASG).
# Active only when var.codestar_connection_arn points at an AVAILABLE
# GitHub connection (see connection.tf). Everything here is Terraform-
# managed (Task 9): artifact bucket, IAM roles, CodeBuild project,
# CodeDeploy app/group and the pipeline itself.

resource "random_id" "pipeline_bucket" {
  count       = local.cicd_mode ? 1 : 0
  byte_length = 4
}

resource "aws_s3_bucket" "pipeline_artifacts" {
  count = local.cicd_mode ? 1 : 0

  bucket        = "${local.name}-pipeline-artifacts-${random_id.pipeline_bucket[0].hex}"
  force_destroy = true
  tags          = local.common_tags
}

resource "aws_s3_bucket_versioning" "pipeline_artifacts" {
  count = local.cicd_mode ? 1 : 0

  bucket = aws_s3_bucket.pipeline_artifacts[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "pipeline_artifacts" {
  count = local.cicd_mode ? 1 : 0

  bucket                  = aws_s3_bucket.pipeline_artifacts[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "pipeline_artifacts" {
  count = local.cicd_mode ? 1 : 0

  bucket = aws_s3_bucket.pipeline_artifacts[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ------------------------------------------------------------- IAM roles -----

data "aws_iam_policy_document" "pipeline_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["codepipeline.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "pipeline" {
  count = local.cicd_mode ? 1 : 0

  name               = "${local.name}-codepipeline-role"
  assume_role_policy = data.aws_iam_policy_document.pipeline_assume.json
  tags               = local.common_tags
}

data "aws_iam_policy_document" "pipeline" {
  count = local.cicd_mode ? 1 : 0

  statement {
    sid = "ArtifactBucket"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:GetBucketVersioning",
      "s3:PutObjectAcl",
      "s3:PutObject",
    ]
    resources = [
      aws_s3_bucket.pipeline_artifacts[0].arn,
      "${aws_s3_bucket.pipeline_artifacts[0].arn}/*",
    ]
  }

  statement {
    sid = "GitHubConnection"
    actions = [
      "codestar-connections:UseConnection",
      "codeconnections:UseConnection",
    ]
    resources = [var.codestar_connection_arn]
  }

  statement {
    sid = "StartBuildAndDeploy"
    actions = [
      "codebuild:StartBuild",
      "codebuild:BatchGetBuilds",
      "codedeploy:CreateDeployment",
      "codedeploy:GetApplication",
      "codedeploy:GetDeployment",
      "codedeploy:GetDeploymentGroup",
      "codedeploy:RegisterApplicationRevision",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "pipeline" {
  count = local.cicd_mode ? 1 : 0

  name   = "${local.name}-codepipeline-inline"
  role   = aws_iam_role.pipeline[0].id
  policy = data.aws_iam_policy_document.pipeline[0].json
}

data "aws_iam_policy_document" "codebuild_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["codebuild.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "codebuild" {
  count = local.cicd_mode ? 1 : 0

  name               = "${local.name}-codebuild-role"
  assume_role_policy = data.aws_iam_policy_document.codebuild_assume.json
  tags               = local.common_tags
}

data "aws_iam_policy_document" "codebuild" {
  count = local.cicd_mode ? 1 : 0

  statement {
    sid = "ArtifactBucket"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
    ]
    resources = [
      aws_s3_bucket.pipeline_artifacts[0].arn,
      "${aws_s3_bucket.pipeline_artifacts[0].arn}/*",
    ]
  }

  statement {
    sid = "Logs"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["*"]
  }

  statement {
    sid = "CodeBuildReports"
    actions = [
      "codebuild:CreateReportGroup",
      "codebuild:CreateReport",
      "codebuild:UpdateReport",
      "codebuild:BatchPutTestCases",
      "codebuild:BatchPutCodeCoverages",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "codebuild" {
  count = local.cicd_mode ? 1 : 0

  name   = "${local.name}-codebuild-inline"
  role   = aws_iam_role.codebuild[0].id
  policy = data.aws_iam_policy_document.codebuild[0].json
}

data "aws_iam_policy_document" "codedeploy_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["codedeploy.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "codedeploy" {
  count = local.cicd_mode ? 1 : 0

  name               = "${local.name}-codedeploy-role"
  assume_role_policy = data.aws_iam_policy_document.codedeploy_assume.json
  tags               = local.common_tags
}

# AWS-managed policy for EC2/On-Premises CodeDeploy service role
# (ASG lifecycle hooks, EC2 tagging, ELB registration bookkeeping).
resource "aws_iam_role_policy_attachment" "codedeploy_ec2" {
  count = local.cicd_mode ? 1 : 0

  role       = aws_iam_role.codedeploy[0].name
  policy_arn = "arn:aws:iam::aws:policy/AWSCodeDeployRoleForEC2WithOnPremises"
}

data "aws_iam_policy_document" "codedeploy_extra" {
  count = local.cicd_mode ? 1 : 0

  statement {
    sid = "PipelineArtifacts"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:ListBucket",
    ]
    resources = [
      aws_s3_bucket.pipeline_artifacts[0].arn,
      "${aws_s3_bucket.pipeline_artifacts[0].arn}/*",
    ]
  }

  statement {
    sid = "AsgLifecycle"
    actions = [
      "autoscaling:CompleteLifecycleAction",
      "autoscaling:DescribeAutoScalingGroups",
      "autoscaling:DescribeLifecycleHooks",
      "autoscaling:PutLifecycleHook",
      "autoscaling:DeleteLifecycleHook",
      "ec2:DescribeInstances",
      "ec2:DescribeInstanceStatus",
      "tag:GetResources",
      "tag:TagResources",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "codedeploy_extra" {
  count = local.cicd_mode ? 1 : 0

  name   = "${local.name}-codedeploy-inline"
  role   = aws_iam_role.codedeploy[0].id
  policy = data.aws_iam_policy_document.codedeploy_extra[0].json
}

# -------------------------------------------------------------- CodeBuild ---

resource "aws_codebuild_project" "backend" {
  count = local.cicd_mode ? 1 : 0

  name         = "${local.name}-build"
  description  = "Builds the Module 4/9 Rust backend (cargo build --release) for CodeDeploy"
  service_role = aws_iam_role.codebuild[0].arn

  artifacts {
    type = "CODEPIPELINE"
  }

  cache {
    type = "NO_CACHE"
  }

  environment {
    type                        = "LINUX_CONTAINER"
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = var.codebuild_image
    privileged_mode             = false
    image_pull_credentials_type = "SERVICE_ROLE"
  }

  source {
    type      = "CODEPIPELINE"
    buildspec = "buildspec.yml"
  }

  logs_config {
    cloudwatch_logs {
      group_name  = "${local.name}-build"
      stream_name = "build"
    }
  }

  tags = local.common_tags
}

# -------------------------------------------------------------- CodeDeploy --

resource "aws_codedeploy_app" "backend" {
  count = local.cicd_mode ? 1 : 0

  name = "${local.name}-backend"
  # AWS provider v6: EC2/on-premises apps use compute_platform "Server".
  compute_platform = "Server"

  tags = local.common_tags
}

resource "aws_codedeploy_deployment_group" "backend" {
  count = local.cicd_mode ? 1 : 0

  app_name              = aws_codedeploy_app.backend[0].name
  deployment_group_name = "${local.name}-backend-asg-dg"
  service_role_arn      = aws_iam_role.codedeploy[0].arn

  autoscaling_groups = [aws_autoscaling_group.backend[0].name]

  deployment_config_name = var.codedeploy_config

  deployment_style {
    deployment_option = "WITHOUT_TRAFFIC_CONTROL"
    deployment_type   = "IN_PLACE"
  }

  auto_rollback_configuration {
    enabled = true
    events  = ["DEPLOYMENT_FAILURE"]
  }

  depends_on = [aws_autoscaling_attachment.backend]
}

# -------------------------------------------------------------- CodePipeline -

resource "aws_codepipeline" "bazarbd" {
  count = local.cicd_mode ? 1 : 0

  name     = "${local.name}-pipeline"
  role_arn = aws_iam_role.pipeline[0].arn

  artifact_store {
    location = aws_s3_bucket.pipeline_artifacts[0].id
    type     = "S3"
  }

  stage {
    name = "Source"

    action {
      name             = "GitHub_Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeStarSourceConnection"
      version          = "1"
      output_artifacts = ["SourceOutput"]

      configuration = {
        ConnectionArn        = var.codestar_connection_arn
        FullRepositoryId     = var.github_repository
        BranchName           = var.github_branch
        OutputArtifactFormat = "CODE_ZIP"
        DetectChanges        = "true"
      }
    }
  }

  stage {
    name = "Build"

    action {
      name             = "CodeBuild_Backend"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["SourceOutput"]
      output_artifacts = ["BuildOutput"]

      configuration = {
        ProjectName = aws_codebuild_project.backend[0].name
      }
    }
  }

  stage {
    name = "Deploy"

    action {
      name            = "CodeDeploy_ASG"
      category        = "Deploy"
      owner           = "AWS"
      provider        = "CodeDeploy"
      version         = "1"
      input_artifacts = ["BuildOutput"]

      configuration = {
        ApplicationName     = aws_codedeploy_app.backend[0].name
        DeploymentGroupName = aws_codedeploy_deployment_group.backend[0].deployment_group_name
      }
    }
  }

  tags = local.common_tags
}
