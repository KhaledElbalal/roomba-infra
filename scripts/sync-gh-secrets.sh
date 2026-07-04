#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../terraform"

GH_API_REPO="KhaledElbalal/roomba"
GH_FRONTEND_REPO="KhaledElbalal/roomba-frontend"

api_secret() {
  echo "  [api]      secret: $1"
  printf '%s' "$2" | gh secret set "$1" --repo "$GH_API_REPO"
}

frontend_secret() {
  echo "  [frontend] secret: $1"
  printf '%s' "$2" | gh secret set "$1" --repo "$GH_FRONTEND_REPO"
}

both_secret() {
  api_secret      "$1" "$2"
  frontend_secret "$1" "$2"
}

both_var() {
  echo "  [both]     var:    $1"
  gh variable set "$1" --repo "$GH_API_REPO"      --body "$2"
  gh variable set "$1" --repo "$GH_FRONTEND_REPO" --body "$2"
}

echo "==> Syncing GitHub Actions variables …"
both_var AWS_REGION "us-east-1"

echo "==> Syncing GitHub Actions secrets …"
both_secret AWS_DEPLOY_ROLE_ARN         "$(terraform output -raw github_deploy_role_arn)"
both_secret ROUTE53_ZONE_ID             "$(terraform output -raw route53_zone_id)"
both_secret SCALING_CONFIG_ARN          "$(terraform output -raw scaling_config_arn)"

both_secret APPRUNNER_ACCESS_ROLE_ARN   "$(terraform output -raw apprunner_access_role_arn)"
both_secret APPRUNNER_INSTANCE_ROLE_ARN "$(terraform output -raw apprunner_instance_role_arn)"
api_secret  ECS_AGENT_TASK_FAMILY       "$(terraform output -raw agent_task_family)"
api_secret  ECS_CLUSTER                 "$(terraform output -raw ecs_cluster)"
api_secret  AGENT_SUBNETS               "$(terraform output -raw agent_subnet_ids)"
api_secret  AGENT_SECURITY_GROUP        "$(terraform output -raw agent_security_group_id)"
api_secret  RUN_QUEUE_URL               "$(terraform output -raw run_queue_url)"
api_secret  APP_KEYS_SECRET_ARN         "$(terraform output -raw app_keys_secret_arn)"
api_secret  DB_POOLED_SECRET_ARN        "$(terraform output -raw db_pooled_secret_arn)"
api_secret  DB_DIRECT_SECRET_ARN        "$(terraform output -raw db_direct_secret_arn)"
api_secret  NEON_PROJECT_ID             "$(terraform output -raw neon_project_id)"
api_secret  NEON_PROD_BRANCH_ID         "$(terraform output -raw neon_prod_branch_id)"
api_secret  RAILS_MASTER_KEY_SECRET_ARN "$(terraform output -raw rails_master_key_secret_arn)"

frontend_secret NEON_AUTH_BASE_URL_SECRET_ARN "$(terraform output -raw neon_auth_base_url_secret_arn)"
frontend_secret NEON_AUTH_COOKIE_SECRET_ARN   "$(terraform output -raw neon_auth_cookie_secret_arn)"
both_secret     NEON_AUTH_BRIDGE_SECRET_ARN   "$(terraform output -raw neon_auth_bridge_secret_arn)"

echo ""
echo "==> Secrets still needed manually:"
echo ""
echo "  1. Set the Neon API key (must be account-level, not project-scoped):"
echo "       gh secret set NEON_API_KEY --repo ${GH_API_REPO}"
echo ""
echo "  2. Populate RAILS_MASTER_KEY — required or the API will not boot."
echo "     The value is the contents of the API repo's config/master.key:"
echo "       aws secretsmanager put-secret-value \\"
echo "         --secret-id $(terraform output -raw rails_master_key_secret_arn) \\"
echo "         --secret-string \"\$(cat ../../roomba/config/master.key)\""
echo ""
echo "  3. Populate the frontend Neon Auth secrets (each holds ONE plain value):"
echo ""
echo "     a) BASE_URL — your Neon Auth instance URL (only you know this):"
echo "        aws secretsmanager put-secret-value \\"
echo "          --secret-id $(terraform output -raw neon_auth_base_url_secret_arn) \\"
echo "          --secret-string 'https://<your-neon-auth-base-url>'"
echo ""
echo "     b) COOKIE_SECRET — app-internal, generate any 32-byte value:"
echo "        aws secretsmanager put-secret-value \\"
echo "          --secret-id $(terraform output -raw neon_auth_cookie_secret_arn) \\"
echo "          --secret-string \"\$(openssl rand -hex 32)\""
echo ""
echo "     c) BRIDGE_SECRET — shared by BOTH services. The frontend and the Rails"
echo "        API both reference this same secret ARN (frontend signs, API verifies),"
echo "        so you set it ONCE here — no copying into app-keys needed:"
echo "        aws secretsmanager put-secret-value \\"
echo "          --secret-id $(terraform output -raw neon_auth_bridge_secret_arn) \\"
echo "          --secret-string \"\$(openssl rand -hex 32)\""
echo ""
echo "  4. Set the API's non-secret Neon Auth config as GitHub secrets (derived from"
echo "     your Neon Auth instance — JWKS_URL is required, the others optional):"
echo "       gh secret set NEON_AUTH_JWKS_URL --repo ${GH_API_REPO} --body 'https://<neon-auth-base>/.well-known/jwks.json'"
echo "       gh secret set NEON_AUTH_ISSUER   --repo ${GH_API_REPO} --body '<issuer>'      # optional"
echo "       gh secret set NEON_AUTH_AUDIENCE --repo ${GH_API_REPO} --body '<audience>'    # optional"
echo "       gh secret set FRONTEND_ORIGIN    --repo ${GH_API_REPO} --body 'https://roomba.khaledibrahim.tech'  # CORS"
echo ""
echo "==> After the API deploys to main for the first time:"
echo ""
echo "  5. Get the API App Runner URL:"
echo "       aws apprunner list-services \\"
echo "         --query \"ServiceSummaryList[?ServiceName=='roomba-api-prod'].ServiceUrl | [0]\" \\"
echo "         --output text"
echo ""
echo "  6. Set the frontend secret (replace <url> with the output above):"
echo "       gh secret set NEXT_PUBLIC_API_URL --repo ${GH_FRONTEND_REPO} --body 'https://<url>'"
echo ""
echo "  7. Push to main on the frontend repo to trigger its first deploy."
echo ""
echo "==> After the frontend deploys (run: terraform apply to sync state), add DNS in Namecheap:"
echo "       terraform output frontend_domain_dns_target        # CNAME for roomba.khaledibrahim.tech"
echo "       terraform output frontend_cert_validation_records  # TLS cert validation CNAMEs"
