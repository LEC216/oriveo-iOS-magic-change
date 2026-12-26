# LecStudio VPS Server

This directory contains the VPS-hosted control plane. The iOS app is a remote controller; it is
not responsible for keeping agent tasks alive.

## Current scaffold

- FastAPI service with liveness and readiness endpoints.
- Python 3.12 runtime, non-root container user.
- No provider credentials or GitHub credentials are committed.
- CORS is deny-by-default until the authenticated iOS/API origin policy is defined.

## Deployment status

This is a source scaffold only. It has **not** been deployed to the user's freshly reinstalled
Tencent Cloud Singapore VPS. Do not claim the VPS is configured until access is provided and
runtime checks succeed.

## Planned services

1. API authentication and device/session management.
2. PostgreSQL persistence for projects, conversations, tasks and scoped memory.
3. Redis-backed durable task queue and worker leases.
4. DeepSeek provider adapter with bounded retries and budget controls.
5. Per-project Git workspaces and auditable GitHub operations.
6. WebSocket event stream for iOS task/status updates.

## Local development

```sh
python -m venv .venv
. .venv/bin/activate
pip install -e '.[dev]'
uvicorn app.main:app --reload
```

Before public deployment, add authentication, TLS termination, rate limits, request validation,
secret injection and firewall restrictions. Do not expose this scaffold directly to the internet.
