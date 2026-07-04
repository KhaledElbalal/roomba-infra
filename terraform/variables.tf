variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "env" {
  type = string
  validation {
    condition     = contains(["dev", "prod"], var.env)
    error_message = "env must be dev or prod."
  }
}

variable "github_owner" {
  type = string
}

variable "github_repo" {
  type = string
}

variable "github_frontend_repo" {
  type = string
}

variable "api_image" {
  type = string
}

variable "agent_image" {
  type = string
}

variable "frontend_image" {
  type = string
}

variable "neon_region" {
  type    = string
  default = "aws-us-east-1"
}

variable "neon_org_id" {
  type = string
}
