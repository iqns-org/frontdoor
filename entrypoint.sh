#!/bin/sh
set -e

# ---------------------------------------------------------
# frontdoor entrypoint — generic edge container
# Reads /etc/frontdoor/config.yaml for tenant config:
#   domain, branding.label/caption/color, proxy.url
# ---------------------------------------------------------

WG_IFACE="${WG_INTERFACE:-wg0}"
WG_PORT="${WG_LISTEN_PORT:-51820}"
WG_ADDR="${WG_ADDRESS:-10.88.0.2/24}"
WG_DIR="/etc/wireguard"
CONFIG_FILE="${FRONTDOOR_CONFIG:-/etc/frontdoor/config.yaml}"

mkdir -p "$WG_DIR"

# 1. Generate server keypair if missing
if [ ! -f "$WG_DIR/private.key" ]; then
    echo "[frontdoor] generating WireGuard keypair"
    wg genkey | tee "$WG_DIR/private.key" | wg pubkey > "$WG_DIR/public.key"
    chmod 600 "$WG_DIR/private.key"
fi

SERVER_PRIVKEY=$(cat "$WG_DIR/private.key")
SERVER_PUBKEY=$(cat "$WG_DIR/public.key")

echo "[frontdoor] server public key: $SERVER_PUBKEY"

# 2. Write wg0.conf (peers added dynamically via peer API)
cat > "$WG_DIR/wg0.conf" <<WGCONF
[Interface]
PrivateKey = $SERVER_PRIVKEY
ListenPort = $WG_PORT
WGCONF

# 3. Bring up wg0
ip link add dev "$WG_IFACE" type wireguard 2>/dev/null || true
wg setconf "$WG_IFACE" "$WG_DIR/wg0.conf"
ip address add "$WG_ADDR" dev "$WG_IFACE" 2>/dev/null || true
ip link set up dev "$WG_IFACE"

echo "[frontdoor] $WG_IFACE up at $WG_ADDR"

# 4. Parse tenant config from /etc/frontdoor/config.yaml
DOMAIN=""
BRAND_NAME=""
CAPTION=""
COLOR="#0f766e"
PROXY_URL=""

if [ -f "$CONFIG_FILE" ]; then
    # Simple YAML parse: domain, branding.label/caption/color, proxy.url
    in_branding=0
    in_proxy=0
    while IFS= read -r line; do
        # Strip comments and trailing whitespace
        line=$(echo "$line" | sed 's/#.*//' | sed 's/[[:space:]]*$//')
        [ -z "$line" ] && continue

        # Detect section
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

# 5. Build edge container CLI args
EDGE_ARGS="--addr=:8080 --domain=$DOMAIN --mesh-cidrs=10.88.0.0/24 --peer-verification=cidr"
[ -n "$BRAND_NAME" ] && EDGE_ARGS="$EDGE_ARGS --brand-name=$BRAND_NAME"
[ -n "$CAPTION" ] && EDGE_ARGS="$EDGE_ARGS --caption=$CAPTION"
[ -n "$COLOR" ] && EDGE_ARGS="$EDGE_ARGS --accent-color=$COLOR"
[ -n "$PROXY_URL" ] && EDGE_ARGS="$EDGE_ARGS --redirect-url=$PROXY_URL"

echo "[frontdoor] edge args: $EDGE_ARGS"

# 6. Start nginx (serves static HTML, proxies to edge on :8080)
nginx -g 'daemon off;' &
NGINX_PID=$!

# 7. Start peer API (manages WireGuard peers on :8081)
python3 /app/peer-api.py &
PEER_PID=$!

# 8. Start edge container (mesh-aware front door on :8080)
/app/ingress-wg-frontdoor $EDGE_ARGS &
EDGE_PID=$!

# Wait for any to exit
wait -n
