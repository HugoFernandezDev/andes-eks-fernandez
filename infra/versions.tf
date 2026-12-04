terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Proyecto  = "AP7"
      Alumno    = var.student_tag
      ManagedBy = "Terraform"
      Cluster   = var.cluster_name
    }
  }
}
