# Roomba — Local Development Stack

A Docker Compose stack that runs Roomba end-to-end on your machine:

| Service      | What it is                          | URL / Port                     |
| ------------ | ----------------------------------- | ------------------------------ |
| `frontend`   | Next.js app (Neon Auth login)       | http://localhost:3001          |
| `backend`    | Rails API (verifies Neon Auth JWTs) | http://localhost:3000          |
| `neon-local` | Neon Local proxy → persistent branch | `postgres://…@localhost:5432` |

```
Browser ──> frontend (:3001) ──Bearer JWT──> backend (:3000) ──SQL──> neon-local (:5432) ──> Neon cloud branch
```

## Prerequisites

- **Docker** with the Compose plugin (`docker compose version` should work).
- A **Neon project** with **Neon Auth enabled** (Neon Console → Auth).
- A **persistent dev branch** in that project (so users/data survive `docker compose down`).
- Neon API key, project ID, and the dev branch ID.

## Setup

```bash
cd roomba-infra/local
./bin/setup            # copies .env.example -> .env (if missing) and prints next steps
```

Then edit `.env` and fill in the values (all blanks):

| Variable                                         | Service     | Where it comes from                         |
| ------------------------------------------------ | ----------- | ------------------------------------------- |
| `NEON_API_KEY`, `NEON_PROJECT_ID`, `NEON_BRANCH_ID` | neon-local | Neon Console (persistent dev branch)        |
| `DATABASE_URL`                                   | backend     | preset → points at the `neon-local` proxy   |
| `NEON_AUTH_BASE_URL`, `NEON_AUTH_COOKIE_SECRET`  | frontend    | Neon Console; secret: `openssl rand -hex 32`|
| `NEON_AUTH_JWKS_URL`, `NEON_AUTH_ISSUER`, `NEON_AUTH_AUDIENCE` | backend | Neon Console (JWT verification)        |
| `NEXT_PUBLIC_API_URL`, `FRONTEND_ORIGIN`         | both        | preset (localhost URLs)                     |
| `RAILS_ENV`, `SECRET_KEY_BASE`                   | backend     | `SECRET_KEY_BASE`: `openssl rand -hex 64`   |

> `.env` is **gitignored** — never commit it. Only `.env.example` (names + safe
> placeholders) is committed.

## Run

```bash
./bin/dev              # docker compose up --build (Ctrl-C to stop)
./bin/dev -d           # detached
./bin/down             # stop (keeps DB; named volumes kept)
./bin/down -v          # also drop local build volumes (bundle/node_modules/.next)
```

The backend's dev container runs `db:prepare` on boot. To run it explicitly:

```bash
./bin/setup --db       # docker compose run --rm backend bin/rails db:prepare
```

## Verify (end-to-end)

```bash
curl -s    localhost:3000/up        # backend health  -> 200
curl -i    localhost:3000/api/me    # no token        -> 401
```

Then in a browser:

1. Open **http://localhost:3001**.
2. Sign in via Neon Auth (email or GitHub social login).
3. You land on `/dashboard`, which shows your Neon Auth user **and** the JSON returned
   by `GET /api/me` on the Rails backend — proving the authenticated round-trip.

Persistence check: `./bin/down && ./bin/dev`, sign in again — the same user is still
present because the dev branch is persistent.

## Notes

- **Persistent branch:** the `neon-local` service binds to your existing branch via the
  container's `BRANCH_ID` (sourced from `NEON_BRANCH_ID` in `.env`) and sets
  `DELETE_BRANCH=false`. It does **not** use `PARENT_BRANCH_ID`, which would create an
  ephemeral branch deleted on shutdown.
- The DB password in `DATABASE_URL` (`neon:npg`) is the fixed local Neon Local
  credential, not a secret.
