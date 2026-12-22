#!/bin/sh
set -e

# ---------------------------------------------------------
# frontdoor entrypoint
# 1. Generate server keypair if missing
# 2. Write wg0.conf
# 3. Bring up wg0 interface
# 4. Start nginx (serves locked/unlocked HTML on :80)
# 5. Start peer API (manages WireGuard peers on :8081)
# ---------------------------------------------------------

WG_IFACE="${WG_INTERFACE:-wg0}"
WG_PORT="${WG_LISTEN_PORT:-51820}"
WG_ADDR="${WG_ADDRESS:-10.88.0.2/24}"
WG_DIR="/etc/wireguard"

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
Address = $WG_ADDR
WGCONF

# 3. Bring up wg0
ip link add dev "$WG_IFACE" type wireguard 2>/dev/null || true
wg setconf "$WG_IFACE" "$WG_DIR/wg0.conf"
ip address add "$WG_ADDR" dev "$WG_IFACE" 2>/dev/null || true
ip link set up dev "$WG_IFACE"

echo "[frontdoor] $WG_IFACE up at $WG_ADDR"

# 4. Start nginx (serves HTML on :80)
nginx -g 'daemon off;' &
NGINX_PID=$!

# 5. Start peer API (manages WireGuard peers on :8081)
python3 /app/peer-api.py &
PEER_PID=$!

# Wait for either to exit
wait -n
