resource "neon_project" "roomba" {
  name       = "roomba"
  org_id     = var.neon_org_id
  pg_version = 18
  region_id  = var.neon_region

  branch {
    name          = "prod"
    database_name = "roomba"
    role_name     = "roomba_app"
  }

  history_retention_seconds = 21600

  default_endpoint_settings {
    autoscaling_limit_min_cu = 0.25
    autoscaling_limit_max_cu = 0.25
  }
}

locals {
  prod_db_url_pooled = neon_project.roomba.connection_uri_pooler
  prod_db_url_direct = neon_project.roomba.connection_uri
}

resource "neon_branch" "dev" {
  project_id = neon_project.roomba.id
  name       = "dev"
  parent_id  = neon_project.roomba.default_branch_id
}

resource "neon_endpoint" "dev" {
  project_id     = neon_project.roomba.id
  branch_id      = neon_branch.dev.id
  type           = "read_write"
  pooler_enabled = true
  pooler_mode    = "transaction"
}
