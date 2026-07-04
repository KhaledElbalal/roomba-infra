#!/usr/bin/env bash
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
PREFIX="roomba-"
RESTORE_COUNT=1

echo "==> Region: ${REGION}"

echo "==> Finding roomba App Runner services …"
services="$(aws apprunner list-services \
  --region "$REGION" \
  --query "ServiceSummaryList[?starts_with(ServiceName, '${PREFIX}')].[ServiceName,ServiceArn,Status]" \
  --output text)"

resumed=0
skipped=0
if [[ -z "$services" ]]; then
  echo "    None found."
else
  while IFS=$'\t' read -r name arn status; do
    [[ -z "$name" ]] && continue
    case "$status" in
      PAUSED)
        echo "  [resume]  ${name} (${status})"
        aws apprunner resume-service --region "$REGION" --service-arn "$arn" >/dev/null
        resumed=$((resumed + 1))
        ;;
      RUNNING)
        echo "  [skip]    ${name} — already RUNNING"
        skipped=$((skipped + 1))
        ;;
      *)
        echo "  [skip]    ${name} — status ${status}, not PAUSED (try again once it settles)"
        skipped=$((skipped + 1))
        ;;
    esac
  done <<< "$services"
fi

echo "==> Finding roomba ECS services …"
clusters="$(aws ecs list-clusters --region "$REGION" \
  --query "clusterArns[?contains(@, ':cluster/${PREFIX}')]" --output text)"

started=0
skipped_ecs=0
if [[ -z "$clusters" ]]; then
  echo "    No roomba ECS clusters found."
else
  for cluster in $clusters; do
    svc_arns="$(aws ecs list-services --region "$REGION" --cluster "$cluster" \
      --query "serviceArns" --output text)"
    [[ -z "$svc_arns" ]] && continue
    while IFS=$'\t' read -r name desired; do
      [[ -z "$name" ]] && continue
      if [[ "$desired" -eq 0 ]]; then
        echo "  [scale ${RESTORE_COUNT}] ${name} (was 0)"
        aws ecs update-service --region "$REGION" --cluster "$cluster" \
          --service "$name" --desired-count "$RESTORE_COUNT" >/dev/null
        started=$((started + 1))
      else
        echo "  [skip]    ${name} — already at desiredCount ${desired}"
        skipped_ecs=$((skipped_ecs + 1))
      fi
    done < <(aws ecs describe-services --region "$REGION" --cluster "$cluster" --services $svc_arns \
              --query "services[?starts_with(serviceName, '${PREFIX}')].[serviceName,desiredCount]" \
              --output text)
  done
fi

echo "==> Finding roomba EventBridge schedules …"
sched_rows="$(aws scheduler list-schedules --region "$REGION" --name-prefix "$PREFIX" \
  --query 'Schedules[].[Name,GroupName,State]' --output text 2>/dev/null || true)"

enabled=0
skipped_sched=0
if [[ -z "$sched_rows" ]]; then
  echo "    None found."
else
  while IFS=$'\t' read -r name group state; do
    [[ -z "$name" ]] && continue
    if [[ "$state" == "DISABLED" ]]; then
      echo "  [enable]  ${name}"
      body="$(aws scheduler get-schedule --region "$REGION" --name "$name" --group-name "$group" \
        | jq -c '{Name,GroupName,ScheduleExpression,ScheduleExpressionTimezone,FlexibleTimeWindow,Target,State:"ENABLED"} | with_entries(select(.value != null))')"
      if aws scheduler update-schedule --region "$REGION" --cli-input-json "$body" >/dev/null; then
        enabled=$((enabled + 1))
      else
        echo "    warning: could not enable ${name}"
      fi
    else
      echo "  [skip]    ${name} — already ${state}"
      skipped_sched=$((skipped_sched + 1))
    fi
  done <<< "$sched_rows"
fi

echo ""
echo "==> Done. App Runner resumed ${resumed} (skipped ${skipped}); ECS started ${started} (skipped ${skipped_ecs}); schedules enabled ${enabled} (skipped ${skipped_sched})."
echo "    Changes take ~1 min to settle."
