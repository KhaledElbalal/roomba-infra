# roomba-infra

Infrastructure for the [roomba](https://github.com/KhaledElbalal/roomba) project —
a Rails 8 API + Next.js 16 frontend deployed on AWS with Neon Postgres.

## Architecture

```
                    ┌─────────────────────────────────────────┐
                    │              khaledibrahim.tech          │
                    │         (Route 53 → Namecheap NS)        │
                    └────────────┬──────────────┬─────────────┘
                                 │              │
               roomba.khaledibrahim.tech   roomba-api.khaledibrahim.tech
                                 │              │
                    ┌────────────▼──┐   ┌───────▼──────────────┐
                    │   App Runner  │   │      App Runner       │
                    │   Frontend    │   │      Rails API        │
                    │  (Next.js 16) │   │    (Rails 8 / Puma)   │
                    └────────────┬──┘   └───────┬──────────────┘
                                 │    JWT bridge │
                                 └──────────────┘
                                                │ SQL
                                    ┌───────────▼──────────┐
                                    │   Neon Postgres       │
                                    │  (pooled + direct)    │
                                    └──────────────────────┘

GitHub Actions ──OIDC──► AWS deploy role ──► ECR push + App Runner deploy
```

**Deployed services:**

| Service | URL | Runtime |
|---|---|---|
| Frontend | `https://roomba.khaledibrahim.tech` | Next.js 16 on App Runner |
| API | `https://roomba-api.khaledibrahim.tech` | Rails 8 / Puma on App Runner |
| Agent | — | ECS Fargate (task, not a long-running service) |

**AWS resources managed here:** ECR repos, App Runner services + scaling config, ECS cluster + task definition, IAM roles (OIDC deploy, App Runner access/instance, ECS execution/task), SQS run queue + DLQ, Secrets Manager secrets, Route 53 hosted zone, Neon project + branches.

## Prerequisites

- AWS CLI configured with admin credentials (one-time bootstrap only; CI uses OIDC after)
- Terraform ≥ 1.14
- `gh` CLI authenticated (`gh auth login`)
- `NEON_API_KEY` exported (account-level key, not project-scoped)
- Docker running (to push bootstrap images)

## First-time setup

```bash
cd scripts
export NEON_API_KEY=<your-key>
./bootstrap.sh
```

Bootstrap creates the S3 state bucket, ECR repos, IAM roles, Neon project, and all
supporting resources. It skips App Runner services (they need a real image — CI creates
them on the first push to `main`).

After bootstrap:

```bash
./sync-gh-secrets.sh        # push Terraform outputs to GitHub Actions secrets
```

Then populate secrets that bootstrap can't know:

```bash
# Rails master key (from the API repo)
aws secretsmanager put-secret-value \
  --secret-id "roomba/prod/rails-master-key" \
  --secret-string "$(cat ../../roomba/config/master.key)"

# Neon Auth — BASE_URL from your Neon Auth console
aws secretsmanager put-secret-value \
  --secret-id "roomba/prod/frontend-neon-auth-base-url" \
  --secret-string "https://<your-neon-auth-endpoint>/auth"

# Neon Auth — generated secrets (same bridge secret used by both services)
aws secretsmanager put-secret-value \
  --secret-id "roomba/prod/frontend-neon-auth-cookie-secret" \
  --secret-string "$(openssl rand -hex 32)"

aws secretsmanager put-secret-value \
  --secret-id "roomba/prod/frontend-neon-auth-bridge-secret" \
  --secret-string "$(openssl rand -hex 32)"
```

Set the remaining GitHub secrets:

```bash
gh secret set NEON_AUTH_JWKS_URL --repo KhaledElbalal/roomba \
  --body "https://<neon-auth-endpoint>/.well-known/jwks.json"
gh secret set FRONTEND_ORIGIN    --repo KhaledElbalal/roomba \
  --body "https://roomba.khaledibrahim.tech"
```

Push to `main` on both application repos — CI builds images, creates App Runner services,
and the custom domains come live once ACM validates the DNS records.

## DNS setup

The hosted zone for `khaledibrahim.tech` is in Route 53. After `terraform apply`:

```bash
cd terraform
terraform output route53_name_servers   # set these in Namecheap as custom nameservers
```

DNS records (routing CNAMEs + ACM cert validation CNAMEs) are added automatically by the
deploy workflows whenever a service is recreated. For the initial setup, add them once
manually after `terraform apply` (the deploy workflow logs the records on creation).

## Day-to-day operations

**Deploy:** push to `main` in the application repos. CI builds, pushes to ECR, and
updates the App Runner service in place. The service URL and custom domain are stable
across updates — they only change if the service is deleted and recreated, in which case
the deploy workflow re-associates the custom domain and updates Route 53 automatically.

**Apply infra changes:**

```bash
cd terraform
NEON_API_KEY=<key> terraform apply \
  -var="env=prod" \
  -var="github_owner=KhaledElbalal" \
  -var="github_repo=roomba" \
  -var="github_frontend_repo=roomba-frontend" \
  -var="neon_org_id=org-sparkling-violet-56192146" \
  -var="api_image=placeholder" \
  -var="agent_image=placeholder" \
  -var="frontend_image=placeholder"

cd ../scripts && ./sync-gh-secrets.sh   # if any outputs changed
```

**Rotate a secret:**

```bash
aws secretsmanager put-secret-value \
  --secret-id "roomba/prod/<secret-name>" \
  --secret-string "<new-value>"
# Then redeploy the affected service so App Runner picks up the new value
```

## Preview environments

Opening a PR on `KhaledElbalal/roomba` (owner only — external PRs are blocked) triggers:

1. A Neon branch forked from prod
2. An App Runner preview service (`roomba-api-pr-<N>`) capped at 1 instance
3. A comment on the PR with the preview URL

Preview services are cleaned up two ways:
- **On PR close** — `pr-env-cleanup.yml` deletes the App Runner service and Neon branch
- **TTL** — `pr-env-ttl.yml` runs every 15 minutes and expires services older than 1 hour

## Security

- **No stored AWS credentials** — GitHub Actions authenticates via OIDC. The deploy role
  trust policy is scoped to `repo:KhaledElbalal/roomba:*` and `repo:KhaledElbalal/roomba-frontend:*` exactly.
- **All secrets in Secrets Manager** — no plaintext secrets in environment variables or
  code. App Runner injects them at runtime via `RuntimeEnvironmentSecrets`.
- **Owner-only PR workflows** — preview envs, CI, and cleanup only run for PRs authored
  by `KhaledElbalal`. External contributors cannot spend AWS or Neon resources.
- **Max 1 instance** — all App Runner services use a scaling config capped at `max_size=1`.

## Local development

See [local/README.md](local/README.md) for the Docker Compose stack that runs the full
frontend + backend + Neon Local proxy on your machine.
