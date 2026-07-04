resource "aws_cloudwatch_log_group" "reaper" {
  name              = "/roomba/reaper/${var.env}"
  retention_in_days = 30
}

resource "aws_ecs_task_definition" "reaper" {
  family                   = "roomba-reaper-${var.env}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.worker_execution.arn

  container_definitions = jsonencode([{
    name      = "reaper"
    image     = var.api_image
    essential = true
    command   = ["bundle", "exec", "rake", "roomba:reap"]

    environment = [
      { name = "RAILS_ENV", value = var.env == "prod" ? "production" : "development" },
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
        "awslogs-group"         = aws_cloudwatch_log_group.reaper.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "reaper"
      }
    }
  }])
}
