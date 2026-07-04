data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

resource "aws_security_group" "agent" {
  name        = "roomba-agent-${var.env}"
  description = "Agent task outbound only"
  vpc_id      = data.aws_vpc.default.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_cluster" "roomba" {
  name = "roomba-${var.env}"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_cloudwatch_log_group" "agent" {
  name              = "/roomba/agent/${var.env}"
  retention_in_days = 30
}

data "aws_iam_policy_document" "ecs_exec_secrets" {
  statement {
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.db_url_direct.arn,
      aws_secretsmanager_secret.app_keys.arn,
    ]
  }
}

resource "aws_iam_role_policy" "ecs_exec_secrets" {
  name   = "read-secrets"
  role   = aws_iam_role.ecs_task_execution.id
  policy = data.aws_iam_policy_document.ecs_exec_secrets.json
}

data "aws_iam_policy_document" "agent_task_secrets" {
  statement {
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.db_url_direct.arn,
      aws_secretsmanager_secret.app_keys.arn,
    ]
  }

  statement {
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      "arn:aws:secretsmanager:*:${data.aws_caller_identity.current.account_id}:secret:roomba/integrations/*",
      "arn:aws:secretsmanager:*:${data.aws_caller_identity.current.account_id}:secret:roomba/llm_providers/*",
    ]
  }
}

resource "aws_iam_role_policy" "agent_task_secrets" {
  name   = "read-secrets"
  role   = aws_iam_role.agent_task.id
  policy = data.aws_iam_policy_document.agent_task_secrets.json
}

resource "aws_ecs_task_definition" "agent" {
  family                   = "roomba-agent-${var.env}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 1024
  memory                   = 2048
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.agent_task.arn

  container_definitions = jsonencode([{
    name  = "agent"
    image = var.agent_image

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.agent.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "agent"
      }
    }

    secrets = [{
      name      = "DATABASE_URL_DIRECT"
      valueFrom = aws_secretsmanager_secret.db_url_direct.arn
    }]
  }])

  lifecycle {
    ignore_changes = [container_definitions]
  }
}
