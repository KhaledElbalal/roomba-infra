resource "aws_secretsmanager_secret" "db_url_pooled" {
  name = "roomba/${var.env}/database-url-pooled"
}

resource "aws_secretsmanager_secret_version" "db_url_pooled" {
  secret_id     = aws_secretsmanager_secret.db_url_pooled.id
  secret_string = local.prod_db_url_pooled
}

resource "aws_secretsmanager_secret" "db_url_direct" {
  name = "roomba/${var.env}/database-url-direct"
}

resource "aws_secretsmanager_secret_version" "db_url_direct" {
  secret_id     = aws_secretsmanager_secret.db_url_direct.id
  secret_string = local.prod_db_url_direct
}

resource "aws_secretsmanager_secret" "app_keys" {
  name = "roomba/${var.env}/app-keys"
}

resource "aws_secretsmanager_secret" "rails_master_key" {
  name = "roomba/${var.env}/rails-master-key"
}
