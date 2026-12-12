terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.1"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }

  # Local state is used deliberately for this short-lived assignment
  # environment: it keeps `terraform destroy` to a single command and the
  # state file (which contains the generated DB password) stays local and
  # git-ignored. See README.md "bring up / tear down".
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}
