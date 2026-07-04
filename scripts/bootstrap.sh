#!/usr/bin/env bash
set -euo pipefail

TF_STATE_BUCKET="roomba-tfstate-prod"
GITHUB_OWNER="KhaledElbalal"
GITHUB_REPO="roomba"
GITHUB_FRONTEND_REPO="roomba-frontend"
NEON_ORG_ID="org-sparkling-violet-56192146"
AWS_REGION="us-east-1"

cd "$(dirname "$0")/../terraform"

echo "==> 1/5  Creating S3 state bucket …"
aws s3 mb "s3://${TF_STATE_BUCKET}" --region "$AWS_REGION"
aws s3api put-bucket-versioning \
  --bucket "$TF_STATE_BUCKET" \
  --versioning-configuration Status=Enabled

echo "==> 2/5  Patching bucket name in versions.tf …"
sed -i.bak "s/CHANGEME-roomba-tfstate/${TF_STATE_BUCKET}/" versions.tf
rm versions.tf.bak

echo "==> 3/5  terraform init …"
terraform init

echo "==> 4/5  Applying only ECR repos so we can push bootstrap images …"
terraform apply \
  -target=aws_ecr_repository.api \
  -target=aws_ecr_repository.agent \
  -target=aws_ecr_repository.frontend \
  -var="env=prod" \
  -var="github_owner=${GITHUB_OWNER}" \
  -var="github_repo=${GITHUB_REPO}" \
  -var="github_frontend_repo=${GITHUB_FRONTEND_REPO}" \
  -var="neon_org_id=${NEON_ORG_ID}" \
  -var="api_image=placeholder" \
  -var="agent_image=placeholder" \
  -var="frontend_image=placeholder" \
  -auto-approve

ECR_API=$(terraform output -raw ecr_api_url)
ECR_AGENT=$(terraform output -raw ecr_agent_url)
ECR_FRONTEND=$(terraform output -raw ecr_frontend_url)
ECR_HOST=$(echo "$ECR_API" | cut -d/ -f1)

echo "==> 5/5  Applying everything except App Runner services …"
terraform apply \
  -target=aws_iam_openid_connect_provider.github \
  -target=aws_iam_role.github_deploy \
  -target=aws_iam_role_policy.github_deploy \
  -target=aws_iam_role.ecs_task_execution \
  -target=aws_iam_role_policy_attachment.ecs_task_execution_managed \
  -target=aws_iam_role.agent_task \
  -target=aws_iam_role.apprunner_access \
  -target=aws_iam_role_policy_attachment.apprunner_ecr \
  -target=aws_iam_role.apprunner_instance \
  -target=aws_ecs_cluster.roomba \
  -target=aws_cloudwatch_log_group.agent \
  -target=aws_security_group.agent \
  -target=aws_sqs_queue.run_dlq \
  -target=aws_sqs_queue.runs \
  -target=aws_sqs_queue_redrive_allow_policy.run_dlq \
  -target=aws_secretsmanager_secret.db_url_pooled \
  -target=aws_secretsmanager_secret.db_url_direct \
  -target=aws_secretsmanager_secret.app_keys \
  -target=neon_project.roomba \
  -target=neon_branch.dev \
  -target=neon_endpoint.dev \
  -var="env=prod" \
  -var="github_owner=${GITHUB_OWNER}" \
  -var="github_repo=${GITHUB_REPO}" \
  -var="github_frontend_repo=${GITHUB_FRONTEND_REPO}" \
  -var="neon_org_id=${NEON_ORG_ID}" \
  -var="api_image=placeholder" \
  -var="agent_image=placeholder" \
  -var="frontend_image=placeholder" \
  -auto-approve

echo ""
echo "Bootstrap complete."
echo ""
echo "Next steps:"
echo "  1. Run ./sync-gh-secrets.sh"
echo "  2. Push to main — CI builds real images and creates the App Runner services"
echo "  3. Once CI completes, run: terraform apply (full, no -target) to sync state"
