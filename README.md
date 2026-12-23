# frontdoor — HTML bastion (generic)

Static HTML/CSS bastion that serves the locked/unlocked home pages for a
Quadra frontdoor domain. Built as a Docker image and deployed on the cloud
VPS gateway behind nginx.

This repo is **generic and public-safe** — it contains no tenant-specific
configuration, SSL cert paths, or domain names. Per-tenant configuration is
provisioned at deploy time from the gitops repo.

## Pages

| Page | Served when |
|------|-------------|
| `/` | Static `index.html` from tenant's `public/` pack |
| `/locked.html` | Generic locked page (fallback) |
| `/unlocked.html` | Generic unlocked page (fallback) |
| `/mesh.html` | Mesh home page from tenant's `public/` pack |
| `/about.html`, `/nodes.html`, etc. | Tenant static files |

## API

| Endpoint | Backend |
|----------|---------|
| `/api/peers` | peer-api.py on :8081 |
| `/healthz`, `/heartbeat`, `/speedtest` | Edge container on :8080 |

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `WG_INTERFACE` | `wg0` | WireGuard interface name |
| `WG_LISTEN_PORT` | `51820` | WireGuard listen port |
| `WG_ADDRESS` | `10.88.0.2/24` | WireGuard interface address |
| `DOMAIN` | — | Tenant public hostname (e.g. trainways.quadra.cafe) |
| `BRAND_NAME` | — | Tenant brand name |
| `COLOR` | `#38bdf8` | Accent color hex |

## Build

```sh
docker build -t registry.quadra.lan:30080/quadra/frontdoor:latest .
docker push registry.quadra.lan:30080/quadra/frontdoor:latest
```

## Deploy

Per-tenant config and static files are provisioned by
`gitops/scripts/do-deploy-frontdoor.sh`, which:

1. Copies the frontdoor binary/files to `/opt/frontdoor/`
2. Copies tenant static files from `tenants/<ns>/<name>/public/` to `/usr/share/nginx/html/`
3. Generates a tenant-specific nginx HTTPS server block
4. Starts peer-api as a systemd service
5. Starts the edge container as a systemd service
