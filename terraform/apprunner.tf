resource "aws_apprunner_auto_scaling_configuration_version" "single" {
  auto_scaling_configuration_name = "roomba-single-${var.env}"
  min_size        = 1
  max_size        = 1
  max_concurrency = 200
}

data "aws_iam_policy_document" "apprunner_instance" {
  statement {
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.db_url_pooled.arn,
      aws_secretsmanager_secret.db_url_direct.arn,
      aws_secretsmanager_secret.app_keys.arn,
      aws_secretsmanager_secret.rails_master_key.arn,
      aws_secretsmanager_secret.neon_auth_base_url.arn,
      aws_secretsmanager_secret.neon_auth_cookie_secret.arn,
      aws_secretsmanager_secret.neon_auth_bridge_secret.arn,
    ]
  }

  statement {
    effect    = "Allow"
    actions   = ["ecs:RunTask"]
    resources = ["*"]
  }

  statement {
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      aws_iam_role.ecs_task_execution.arn,
      aws_iam_role.agent_task.arn,
    ]
  }

  statement {
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.runs.arn]
  }

  statement {
    effect = "Allow"
    actions = [
      "secretsmanager:CreateSecret",
      "secretsmanager:PutSecretValue",
      "secretsmanager:GetSecretValue",
      "secretsmanager:DeleteSecret",
    ]
    resources = [
      "arn:aws:secretsmanager:*:${data.aws_caller_identity.current.account_id}:secret:roomba/integrations/*",
      "arn:aws:secretsmanager:*:${data.aws_caller_identity.current.account_id}:secret:roomba/llm_providers/*",
    ]
  }
}

resource "aws_iam_role_policy" "apprunner_instance" {
  name   = "instance-permissions"
  role   = aws_iam_role.apprunner_instance.id
  policy = data.aws_iam_policy_document.apprunner_instance.json
}

data "aws_iam_policy_document" "agent_sqs" {
  statement {
    effect = "Allow"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
    ]
    resources = [aws_sqs_queue.runs.arn]
  }
}

resource "aws_iam_role_policy" "agent_sqs" {
  name   = "sqs-receive"
  role   = aws_iam_role.agent_task.id
  policy = data.aws_iam_policy_document.agent_sqs.json
}

resource "aws_apprunner_service" "api" {
  service_name                       = "roomba-api-${var.env}"
  auto_scaling_configuration_arn     = aws_apprunner_auto_scaling_configuration_version.single.arn

  source_configuration {
    auto_deployments_enabled = false

    image_repository {
      image_identifier      = var.api_image
      image_repository_type = "ECR"

      image_configuration {
        port = "3000"

        runtime_environment_variables = {
          RAILS_ENV            = var.env
          ECS_CLUSTER          = aws_ecs_cluster.roomba.name
          AGENT_TASK_DEFINITION = aws_ecs_task_definition.agent.family
          AGENT_SUBNETS        = join(",", data.aws_subnets.default.ids)
          AGENT_SECURITY_GROUP = aws_security_group.agent.id
          QUEUE_BACKEND        = "sqs"
          AGENT_BACKEND        = "fargate"
          RUN_QUEUE_URL        = aws_sqs_queue.runs.url
          APP_KEYS_SECRET_ARN  = aws_secretsmanager_secret.app_keys.arn
        }

        runtime_environment_secrets = {
          DATABASE_URL        = aws_secretsmanager_secret.db_url_pooled.arn
          DATABASE_URL_DIRECT = aws_secretsmanager_secret.db_url_direct.arn
          RAILS_MASTER_KEY = aws_secretsmanager_secret.rails_master_key.arn
          NEON_AUTH_BRIDGE_SECRET = aws_secretsmanager_secret.neon_auth_bridge_secret.arn
        }
      }
    }

    authentication_configuration {
      access_role_arn = aws_iam_role.apprunner_access.arn
    }
  }

  instance_configuration {
    instance_role_arn = aws_iam_role.apprunner_instance.arn
  }

  health_check_configuration {
    path     = "/up"
    protocol = "HTTP"
  }
}
