#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../terraform"

ENV="${ENV:-prod}"
CLUSTER="roomba-${ENV}"

TF_VARS=(
  -var="env=${ENV}"
  -var="github_owner=${GITHUB_OWNER:-KhaledElbalal}"
  -var="github_repo=${GITHUB_REPO:-roomba}"
  -var="github_frontend_repo=${GITHUB_FRONTEND_REPO:-roomba-frontend}"
  -var="neon_org_id=${NEON_ORG_ID:-org-sparkling-violet-56192146}"
  -var="api_image=placeholder"
  -var="agent_image=placeholder"
  -var="frontend_image=placeholder"
)

imp() {
  local addr="$1" id="$2"
  echo "==> import ${addr}"
  if terraform state show "$addr" >/dev/null 2>&1; then
    echo "    already in state — skipping"
    return
  fi
  terraform import "${TF_VARS[@]}" "$addr" "$id"
}

imp 'aws_cloudwatch_log_group.worker'                  "/roomba/worker/${ENV}"
imp 'aws_iam_role.worker_execution'                    "roomba-worker-exec-${ENV}"
imp 'aws_iam_role_policy_attachment.worker_execution_managed' \
    "roomba-worker-exec-${ENV}/arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
imp 'aws_iam_role_policy.worker_exec_secrets'          "roomba-worker-exec-${ENV}:read-secrets"
imp 'aws_iam_role.worker_task'                         "roomba-worker-task-${ENV}"
imp 'aws_iam_role_policy.worker_task'                  "roomba-worker-task-${ENV}:worker-permissions"
imp 'aws_ecs_service.worker'                           "${CLUSTER}/roomba-worker-${ENV}"

echo ""
echo "==> Import complete. Now review the plan before applying:"
echo "      terraform plan ${TF_VARS[*]}"
