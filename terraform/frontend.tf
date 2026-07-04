resource "aws_ecr_repository" "frontend" {
  name                 = "roomba-frontend"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "frontend" {
  repository = aws_ecr_repository.frontend.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Expire untagged images after 14 days"
      selection = {
        tagStatus   = "untagged"
        countType   = "sinceImagePushed"
        countUnit   = "days"
        countNumber = 14
      }
      action = { type = "expire" }
    }]
  })
}

resource "aws_secretsmanager_secret" "neon_auth_base_url" {
  name = "roomba/${var.env}/frontend-neon-auth-base-url"
}

resource "aws_secretsmanager_secret" "neon_auth_cookie_secret" {
  name = "roomba/${var.env}/frontend-neon-auth-cookie-secret"
}

resource "aws_secretsmanager_secret" "neon_auth_bridge_secret" {
  name = "roomba/${var.env}/frontend-neon-auth-bridge-secret"
}

resource "aws_apprunner_service" "frontend" {
  service_name                   = "roomba-frontend-${var.env}"
  auto_scaling_configuration_arn = aws_apprunner_auto_scaling_configuration_version.single.arn

  source_configuration {
    auto_deployments_enabled = false

    image_repository {
      image_identifier      = var.frontend_image
      image_repository_type = "ECR"

      image_configuration {
        port = "3000"
        runtime_environment_secrets = {
          NEON_AUTH_BASE_URL      = aws_secretsmanager_secret.neon_auth_base_url.arn
          NEON_AUTH_COOKIE_SECRET = aws_secretsmanager_secret.neon_auth_cookie_secret.arn
          NEON_AUTH_BRIDGE_SECRET = aws_secretsmanager_secret.neon_auth_bridge_secret.arn
        }
      }
    }

    authentication_configuration {
      access_role_arn = aws_iam_role.apprunner_access.arn
    }
  }

  health_check_configuration {
    path     = "/"
    protocol = "HTTP"
  }
}
