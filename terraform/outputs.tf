output "api_url" {
  value = aws_apprunner_service.api.service_url
}

output "ecr_api_url" {
  value = aws_ecr_repository.api.repository_url
}

output "ecr_agent_url" {
  value = aws_ecr_repository.agent.repository_url
}

output "github_deploy_role_arn" {
  value = aws_iam_role.github_deploy.arn
}

output "ecs_cluster" {
  value = aws_ecs_cluster.roomba.name
}

output "ecs_exec_role_arn" {
  value = aws_iam_role.ecs_task_execution.arn
}

output "ecs_agent_task_role_arn" {
  value = aws_iam_role.agent_task.arn
}

output "agent_task_family" {
  value = aws_ecs_task_definition.agent.family
}

output "run_queue_url" {
  value = aws_sqs_queue.runs.url
}

output "run_dlq_url" {
  value = aws_sqs_queue.run_dlq.url
}

output "db_url_pooled" {
  value     = local.prod_db_url_pooled
  sensitive = true
}

output "db_url_direct" {
  value     = local.prod_db_url_direct
  sensitive = true
}

output "apprunner_api_service_arn" {
  value = aws_apprunner_service.api.arn
}

output "apprunner_access_role_arn" {
  value = aws_iam_role.apprunner_access.arn
}

output "apprunner_instance_role_arn" {
  value = aws_iam_role.apprunner_instance.arn
}

output "app_keys_secret_arn" {
  value = aws_secretsmanager_secret.app_keys.arn
}

output "db_pooled_secret_arn" {
  value = aws_secretsmanager_secret.db_url_pooled.arn
}

output "db_direct_secret_arn" {
  value = aws_secretsmanager_secret.db_url_direct.arn
}

output "agent_security_group_id" {
  value = aws_security_group.agent.id
}

output "agent_subnet_ids" {
  value = join(",", data.aws_subnets.default.ids)
}

output "neon_project_id" {
  value = neon_project.roomba.id
}

output "neon_prod_branch_id" {
  value = neon_project.roomba.default_branch_id
}

output "ecr_frontend_url" {
  value = aws_ecr_repository.frontend.repository_url
}

output "rails_master_key_secret_arn" {
  value = aws_secretsmanager_secret.rails_master_key.arn
}

output "neon_auth_base_url_secret_arn" {
  value = aws_secretsmanager_secret.neon_auth_base_url.arn
}

output "neon_auth_cookie_secret_arn" {
  value = aws_secretsmanager_secret.neon_auth_cookie_secret.arn
}

output "neon_auth_bridge_secret_arn" {
  value = aws_secretsmanager_secret.neon_auth_bridge_secret.arn
}

output "apprunner_frontend_service_arn" {
  value = aws_apprunner_service.frontend.arn
}

output "frontend_service_url" {
  value = aws_apprunner_service.frontend.service_url
}

output "route53_zone_id" {
  value       = aws_route53_zone.main.zone_id
  description = "Hosted zone ID — used by CI to upsert DNS records"
}

output "route53_name_servers" {
  value       = aws_route53_zone.main.name_servers
  description = "Set these as the Namecheap custom nameservers for khaledibrahim.tech"
}

output "scaling_config_arn" {
  value       = aws_apprunner_auto_scaling_configuration_version.single.arn
  description = "App Runner scaling config capped at 1 instance"
}
