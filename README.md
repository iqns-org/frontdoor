# frontdoor — HTML bastion

Static HTML/CSS bastion that serves the locked/unlocked home pages for a
Quadra frontdoor domain. Built as a Docker image and deployed on the cloud
VPS gateway behind nginx.

## Pages

- **Locked** (`/locked.html`) — rendered for clients outside the WireGuard
  mesh. Branding only; signals that access requires joining the mesh.
- **Unlocked** (`/unlocked.html`) — rendered for trusted in-mesh clients.
  Optionally redirects them to the configured in-mesh URL.

## Branding

Branding (brand name, caption, accent color, logo URL) is injected at
render time. The Docker image can be built with build args, or the HTML can
be post-processed by the edge controller before serving.

## Build

```sh
docker build -t registry.quadra.lan:30080/quadra/frontdoor:latest .
docker push registry.quadra.lan:30080/quadra/frontdoor:latest
```

## Deploy

Run the container on the gateway droplet behind nginx on port 80/443:

```yaml
# Example docker run
docker run -d \
  --name frontdoor \
  -p 8080:80 \
  registry.quadra.lan:30080/quadra/frontdoor:latest
```

Then nginx proxies `https://<domain>/` → `http://127.0.0.1:8080/locked.html`
or `/unlocked.html` depending on mesh membership.
