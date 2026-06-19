# BoyzChat production deploy

Short, practical checklist for running the BoyzChat server on a remote Linux VM.

## Prerequisites

- A Linux server with Docker Engine + Docker Compose plugin
- A domain name if you want HTTPS
- `git` or another way to copy the repo to the server
- Optional: GIPHY API key

## Environment

Create `.env` from the example and change at least the invite code:

```bash
cp .env.example .env
nano .env
```

Important variables:

- `INITIAL_INVITE_CODE` — set to a strong random value
- `DATABASE_URL` — keep the default SQLite path unless you are moving to another DB
- `UPLOADS_DIR` — keep under `/data/uploads`
- `CORS_ORIGINS` — set to your frontend origin, not `*`, for production
- `GIPHY_API_KEY` — optional, enables GIF search/trending

## Persistence

BoyzChat stores data under `/data` inside the container:

- SQLite DB: `/data/boyzchat.db`
- Uploads: `/data/uploads`

The provided `docker-compose.yml` already mounts a persistent Docker volume at `/data`.
Do not run production with ephemeral container storage.

## Start the server

```bash
docker compose up -d --build
```

Check health:

```bash
curl http://127.0.0.1:8000/health
```

## HTTPS / reverse proxy

Put Caddy, Nginx, Traefik, or a cloud load balancer in front of port `8000`.

Proxy requirements:

- Forward normal HTTP traffic to `127.0.0.1:8000`
- Support WebSocket upgrade for `/ws/...`
- Pass through `/uploads/...` so uploaded media is reachable
- Terminate TLS on the proxy and keep the app private on the VM

Example idea: expose only `80/443` publicly, keep `8000` on localhost.

## Process management

Recommended options:

- `docker compose up -d` with `restart: unless-stopped`
- or a systemd unit that runs `docker compose up -d` at boot

Useful commands:

```bash
docker compose logs -f

docker compose ps

docker compose restart
```

## Firewall

Open only what you need:

- `80/tcp` and `443/tcp` for the reverse proxy
- Do **not** expose `8000/tcp` to the internet if a proxy is in front

If you are testing without a proxy, you can temporarily expose `8000/tcp`, but do not leave it open long-term.

## Updates

1. Back up data first.
2. Pull/copy the new repo version.
3. Rebuild and restart:

```bash
docker compose up -d --build
```

The app initializes the DB on startup, so restarts are usually enough after code changes.

## Backups

Back up both the database and uploads.

If you use the default Docker volume, archive `/data` from the named volume or copy it from a temporary container. Example:

```bash
docker run --rm \
  -v boyzchat_data:/data \
  -v "$PWD/backups:/backup" \
  alpine \
  sh -c 'tar czf /backup/boyzchat-$(date +%F).tgz -C /data .'
```

Keep backups off the server if possible.

## Quick checklist

- [ ] Strong `INITIAL_INVITE_CODE`
- [ ] Persistent `/data` volume
- [ ] TLS reverse proxy in front
- [ ] `CORS_ORIGINS` set correctly
- [ ] Firewall only exposes 80/443
- [ ] Backups tested
