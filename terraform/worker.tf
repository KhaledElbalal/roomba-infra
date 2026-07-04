resource "aws_security_group" "worker" {
  name        = "roomba-worker-${var.env}"
  description = "Worker + reaper tasks, outbound only"
  vpc_id      = data.aws_vpc.default.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_cloudwatch_log_group" "worker" {
  name              = "/roomba/worker/${var.env}"
  retention_in_days = 30
}

resource "aws_iam_role" "worker_execution" {
  name = "roomba-worker-exec-${var.env}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "worker_execution_managed" {
  role       = aws_iam_role.worker_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "worker_exec_secrets" {
  statement {
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.db_url_pooled.arn,
      aws_secretsmanager_secret.rails_master_key.arn,
    ]
  }
}

resource "aws_iam_role_policy" "worker_exec_secrets" {
  name   = "read-secrets"
  role   = aws_iam_role.worker_execution.id
  policy = data.aws_iam_policy_document.worker_exec_secrets.json
}

resource "aws_iam_role" "worker_task" {
  name = "roomba-worker-task-${var.env}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

data "aws_iam_policy_document" "worker_task" {
  statement {
    effect = "Allow"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:GetQueueAttributes",
      "sqs:DeleteMessage",
    ]
    resources = [aws_sqs_queue.runs.arn]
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
}

resource "aws_iam_role_policy" "worker_task" {
  name   = "worker-permissions"
  role   = aws_iam_role.worker_task.id
  policy = data.aws_iam_policy_document.worker_task.json
}

resource "aws_ecs_task_definition" "worker" {
  family                   = "roomba-worker-${var.env}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.worker_execution.arn
  task_role_arn            = aws_iam_role.worker_task.arn

  container_definitions = jsonencode([{
    name      = "worker"
    image     = var.api_image
    essential = true
    command   = ["bundle", "exec", "rake", "roomba:worker"]

    environment = [
      { name = "RAILS_ENV", value = var.env == "prod" ? "production" : "development" },
      { name = "QUEUE_BACKEND", value = "sqs" },
      { name = "AGENT_BACKEND", value = "fargate" },
      { name = "ECS_CLUSTER", value = aws_ecs_cluster.roomba.name },
      { name = "AGENT_TASK_DEFINITION", value = aws_ecs_task_definition.agent.family },
      { name = "AGENT_SUBNETS", value = join(",", data.aws_subnets.default.ids) },
      { name = "AGENT_SECURITY_GROUP", value = aws_security_group.agent.id },
      { name = "RUN_QUEUE_URL", value = aws_sqs_queue.runs.url },
    ]

    secrets = [
      { name = "DATABASE_URL", valueFrom = aws_secretsmanager_secret.db_url_pooled.arn },
      { name = "RAILS_MASTER_KEY", valueFrom = aws_secretsmanager_secret.rails_master_key.arn },
    ]

    mountPoints    = []
    portMappings   = []
    systemControls = []
    volumesFrom    = []

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.worker.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "worker"
      }
    }
  }])
}

resource "aws_ecs_service" "worker" {
  name            = "roomba-worker-${var.env}"
  cluster         = aws_ecs_cluster.roomba.id
  task_definition = aws_ecs_task_definition.worker.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    security_groups  = [aws_security_group.worker.id]
    assign_public_ip = true
  }

  lifecycle {
    ignore_changes = [task_definition, desired_count]
  }
}
