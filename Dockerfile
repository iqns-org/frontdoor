# frontdoor — HTML bastion Docker image
#
# Build:
#   docker build -t registry.quadra.lan:30080/quadra/frontdoor:latest .
#
# Run:
#   docker run -d --name frontdoor -p 8080:80 \
#     registry.quadra.lan:30080/quadra/frontdoor:latest
#
# Then nginx on the gateway proxies https://<domain>/ ->
#   http://127.0.0.1:8080/locked.html   (outside mesh)
#   http://127.0.0.1:8080/unlocked.html (inside mesh)
#
# Branding is injected via URL query params at load time:
#   /locked.html?brandName=Acme&caption=Welcome&accentColor=%230f766e

FROM nginx:1.27-alpine AS build

WORKDIR /usr/share/nginx/html

COPY locked.html unlocked.html brand.js ./

FROM nginx:1.27-alpine

COPY --from=build /usr/share/nginx/html /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
