# GitHub connection for CodePipeline (Task 6 source stage).
#
# AWS requires a one-time browser authorisation for every GitHub
# connection, so Terraform creates it in PENDING state and the operator
# clicks "Update pending connection" once in the AWS console (link in
# README.md). After authorisation the status becomes AVAILABLE and its
# ARN is passed as -var codestar_connection_arn=... to enable cicd.tf.

resource "aws_codestarconnections_connection" "github" {
  name          = "${local.name}-github"
  provider_type = "GitHub"
  tags          = local.common_tags
}
