#!/bin/sh
set -e

# ---------------------------------------------------------
# frontdoor entrypoint — generic edge container
# Reads /etc/frontdoor/config.yaml for tenant config:
#   domain, branding.label/caption/color, proxy.url
# Runs nginx (static HTML + proxy to edge on :8080)
# Runs peer-api.py (WireGuard peer management on :8081)
# ---------------------------------------------------------

CONFIG_FILE="${FRONTDOOR_CONFIG:-/etc/frontdoor/config.yaml}"

# 1. Parse tenant config from /etc/frontdoor/config.yaml
DOMAIN=""
BRAND_NAME=""
CAPTION=""
COLOR="#0f766e"
PROXY_URL=""

if [ -f "$CONFIG_FILE" ]; then
    in_branding=0
    in_proxy=0
    while IFS= read -r line; do
        line=$(echo "$line" | sed 's/#.*//' | sed 's/[[:space:]]*$//')
        [ -z "$line" ] && continue

        case "$line" in
            branding:) in_branding=1; in_proxy=0 ;;
            proxy:)    in_branding=0; in_proxy=1 ;;
            *)         in_branding=0; in_proxy=0 ;;
        esac

        key=$(echo "$line" | sed 's/:.*//' | sed 's/[[:space:]]*$//' | sed 's/^[[:space:]]*//')
        val=$(echo "$line" | sed 's/^[^:]*:[[:space:]]*//' | sed 's/^"//' | sed 's/"$//')

        case "$key" in
            domain) DOMAIN="$val" ;;
            label)  [ $in_branding -eq 1 ] && BRAND_NAME="$val" ;;
            caption)[ $in_branding -eq 1 ] && CAPTION="$val" ;;
            color)  [ $in_branding -eq 1 ] && COLOR="$val" ;;
            url)    [ $in_proxy -eq 1 ] && PROXY_URL="$val" ;;
        esac
    done < "$CONFIG_FILE"
fi

[ -z "$DOMAIN" ] && DOMAIN="localhost"
[ -z "$BRAND_NAME" ] && BRAND_NAME="$DOMAIN"

echo "[frontdoor] domain=$DOMAIN brand=$BRAND_NAME caption=$CAPTION color=$COLOR proxy=$PROXY_URL"

# 2. Start nginx (serves static HTML, proxies / to edge container on :8080)
nginx -g 'daemon off;' &
NGINX_PID=$!

# 3. Start peer API (manages WireGuard peers on :8081)
python3 /app/peer-api.py &
PEER_PID=$!

# Wait for either to exit
wait -n
