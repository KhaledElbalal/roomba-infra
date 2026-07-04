terraform {
  required_version = ">= 1.14"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.60"
    }
    neon = {
      source  = "kislerdm/neon"
      version = "~> 0.9"
    }
  }

  backend "s3" {
    bucket       = "roomba-tfstate-prod"
    key          = "roomba/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "roomba"
      ManagedBy = "terraform"
      Env       = var.env
    }
  }
}

provider "neon" {
}
