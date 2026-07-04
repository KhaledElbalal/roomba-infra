# roomba-infra — Claude Code Guide

## What this repo manages

AWS + Neon infrastructure for the roomba project (Rails 8 API + Next.js 16 frontend).
All cloud resources except App Runner services themselves are Terraform-managed.
App Runner services are created/updated by CI workflows in the application repos because
Terraform can't satisfy the chicken-and-egg requirement of a valid ECR image at plan time.

## Repo layout

```
terraform/          Terraform root module (single workspace, env=prod)
  apprunner.tf      Instance role policies, scaling config, API App Runner service
  ecr.tf            ECR repositories (api, agent, frontend)
  fargate.tf        ECS cluster, agent task definition, CloudWatch log group, VPC data sources
  frontend.tf       Frontend ECR repo, Neon Auth secrets, frontend App Runner service
  iam.tf            GitHub OIDC provider, deploy role, ECS/App Runner IAM roles
  neon.tf           Neon project, prod branch, dev branch + endpoint
  outputs.tf        All outputs consumed by sync-gh-secrets.sh
  route53.tf        Hosted zone for khaledibrahim.tech
  secrets.tf        Secrets Manager secrets (DB URLs, app-keys, rails-master-key)
  sqs.tf            Run queue + DLQ
  worker.tf         roomba-worker-prod ECS service (SQS consumer) + its roles/SG/logs
  reaper.tf         roomba-reaper-prod task def + log group (rake roomba:reap)
  scheduler.tf      EventBridge schedule (every 5 min) + role that runs the reaper
  variables.tf      All input variables (no defaults except region/neon_region)
  versions.tf       Provider pins + S3 backend (bucket: roomba-tfstate-prod)

scripts/
  bootstrap.sh      One-time setup: S3 state bucket, ECR repos, IAM, Neon project
  sync-gh-secrets.sh  Reads terraform outputs → pushes to GitHub Actions secrets/vars
  import-worker.sh  One-time: import the hand-created worker resources into TF state
  down.sh           Cost management: pause App Runner + scale worker to 0 + disable reaper schedule
  up.sh             Cost management: resume App Runner + restore worker + re-enable reaper schedule

local/              Docker Compose stack for local development (see local/README.md)
```

## Running Terraform

There is no tfvars file — pass variables every time:

```bash
cd terraform

# Plan (safe to run anytime)
NEON_API_KEY=<key> terraform plan \
  -var="env=prod" \
  -var="github_owner=KhaledElbalal" \
  -var="github_repo=roomba" \
  -var="github_frontend_repo=roomba-frontend" \
  -var="neon_org_id=org-sparkling-violet-56192146" \
  -var="api_image=placeholder" \
  -var="agent_image=placeholder" \
  -var="frontend_image=placeholder"

# Apply (same flags)
NEON_API_KEY=<key> terraform apply [same vars]
```

`api_image`, `agent_image`, `frontend_image` only matter for the App Runner service resources.
Use `placeholder` when targeting other resources with `-target`.

## Key design decisions

**OIDC — no stored AWS keys.**
The GitHub deploy role (`roomba-github-deploy-prod`) trusts
`repo:KhaledElbalal/roomba:*` and `repo:KhaledElbalal/roomba-frontend:*` only.
Casing is exact — IAM `StringLike` is case-sensitive and GitHub OIDC sub claims use
the canonical login casing (`KhaledElbalal`, not `khaledelbalal`).

**App Runner services are CI-owned, not Terraform-owned.**
Terraform defines the App Runner service resources for state tracking, but the deploy
workflows in the application repos are the authoritative source for service configuration
(image, env vars, secrets). The Terraform resource and the live service can drift;
a full `terraform apply` will reconcile them but requires a real image.

**Single Neon DB.**
The API uses one Neon database for everything (app data + solid_queue).
solid_cache and solid_cable are removed from the Gemfile; solid_queue runs on the
primary DB via a migration (not a separate `:queue` database).

**Secrets Manager — one value per secret.**
App Runner `RuntimeEnvironmentSecrets` does not support the `${arn}:json-key::` suffix
that Fargate supports. Every env var that needs a secret value gets its own
Secrets Manager secret.

**Route 53 owns khaledibrahim.tech DNS.**
Namecheap nameservers point to Route 53. DNS records (routing CNAMEs + ACM cert
validation CNAMEs) are managed by CI after any App Runner service recreation.
Custom domains: `roomba.khaledibrahim.tech` (frontend), `roomba-api.khaledibrahim.tech` (API).

**Scaling capped at 1 instance.**
All App Runner services (prod + preview) use the `roomba-single-prod` auto-scaling
configuration: `min_size=1, max_size=1`. This prevents unexpected scaling costs.

**Preview environments are owner-only.**
PR preview workflows check `github.event.pull_request.user.login == 'KhaledElbalal'`
before running. External PRs on the public repo produce no AWS or Neon resources.

## Secrets that live outside Terraform

These must be populated manually after bootstrap:

| Secret path | What it holds |
|---|---|
| `roomba/prod/rails-master-key` | Contents of `roomba/config/master.key` |
| `roomba/prod/frontend-neon-auth-base-url` | Neon Auth instance URL |
| `roomba/prod/frontend-neon-auth-cookie-secret` | Random 32-byte hex |
| `roomba/prod/frontend-neon-auth-bridge-secret` | Shared HS256 signing secret (frontend + API) |

DB URL secrets (`roomba/prod/database-url-pooled`, `roomba/prod/database-url-direct`) are
populated by `aws_secretsmanager_secret_version` resources in `secrets.tf` via the Neon
Terraform provider — they are set automatically during `terraform apply`.

## Temporarily shutting down for cost management

Run these via `make down` / `make up` (and `make status` to see current state) —
thin wrappers over the scripts below. They stay as scripts rather than
`terraform apply` because App Runner has no "paused" state Terraform can set
(pause/resume is an imperative API call), so a pure-Terraform up/down isn't
possible while the stack runs on App Runner.

`scripts/down.sh` stops the always-on compute costs: it pauses every roomba
App Runner service (api, frontend, PR previews) via `apprunner pause-service`,
scales every roomba ECS service (the `roomba-worker-prod` SQS consumer) to
desiredCount 0, and disables the reaper EventBridge schedule. `scripts/up.sh` reverses both. Pausing/scaling preserves each
service's config, secrets, custom domains, and Terraform state — no redeploy is
needed and no data is touched. Prefer this over `terraform destroy`, which would
delete the Neon database and require a real image to rebuild.

**The worker + reaper stack** (`worker.tf`, `reaper.tf`, `scheduler.tf`) was
originally created by a `terraform apply` on 2026-07-01 whose `.tf` source was
then lost, leaving the resources tracked in S3 state but absent from config. It
was reconstructed from `terraform state show` on 2026-07-04. If `terraform plan`
ever wants to *destroy* the reaper schedule, scheduler role, worker security
group, or `roomba-worker-exec-prod`, the config has drifted from state again —
do not apply; reconcile first. The worker and reaper share the
`roomba-worker-exec-prod` execution role and the `roomba-worker-prod` security
group. Its running image is CI-owned like App Runner: `deploy-prod.yml`
registers a fresh revision and force-new-deployments the service each push
(`worker.tf` sets `ignore_changes = [task_definition, desired_count]` so apply and
`down.sh` don't fight CI). The pause scripts find it by the `roomba-` name prefix,
so no ARN wiring is needed.

Image ownership differs by component (we kept the CI-driven model):
- **App Runner API/frontend + agent task def** — CI-owned. The agent task def has
  `ignore_changes = [container_definitions]` so a `placeholder` apply can't
  register a broken revision (it's on CI revision 21+).
- **Worker** — CI-owned via the `deploy-prod.yml` worker step (service ignores
  `task_definition`).
- **Reaper** — *Terraform-owned*; no CI step updates it, so it does NOT auto-update
  on deploys and can run stale code. Refresh it deliberately with:
  `terraform apply -target=aws_ecs_task_definition.reaper -target=aws_scheduler_schedule.reaper -var="api_image=<current roomba-api ECR url>" [other vars]`.

Everything else is left alone deliberately: Neon is free tier and auto-suspends
to zero, and Route 53 / ECR / SQS / CloudWatch are pennies. The one App Runner
knob the scripts do NOT change is instance size — both services currently run on
the default 1 vCPU / 2 GB (no `instance_configuration` block), which is the main
right-sizing opportunity if costs need trimming while staying up.

**Keep these two scripts in sync with the infra.** They discover App Runner and
ECS services by the `roomba-` prefix, so adding another of either needs no change.
But if a *new* always-on, separately-billed resource is introduced (a NAT gateway,
an always-on RDS/EC2 instance, a provisioned OpenSearch domain, or a Neon endpoint
taken off the auto-suspending free tier), add explicit stop/start handling for it
to `down.sh` and `up.sh`, and update the lists above. `up.sh` restores ECS
services to desiredCount 1 (`RESTORE_COUNT`) — bump it if a worker needs more.

## After any Terraform apply

Run `scripts/sync-gh-secrets.sh` to push updated outputs to GitHub Actions secrets.
The script requires `gh` CLI authenticated and `NEON_API_KEY` exported.
