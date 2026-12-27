#!/usr/bin/env python3
"""
peer-api.py — HTTP API for managing WireGuard peers on the frontdoor.

Endpoints:
  GET  /peers              — list all peers
  POST /peers              — add a peer (JSON: publicKey, name, allowedIPs, persistentKeepalive)
  DELETE /peers/<pubkey>   — remove a peer

The peer list is persisted to /etc/wireguard/peers.json and applied to wg0.

Apply contract (matters — get this wrong and peers silently never bind):
  * `wg setconf` REJECTS `Address=` lines (addresses are a routing-layer
    concern; wg-quick strips them before calling setconf). The rendered
    wg0.conf therefore carries PrivateKey/ListenPort + peers only; the
    tunnel address/MTU are applied idempotently via `ip` here.
  * The interface is ensured (link/address/MTU/up) BEFORE setconf so a cold
    host converges without wg-quick (which segfaults on kernel 7.0 with the
    bookworm toolchain vintage — see devops/docker/wireguard).
"""

import json
import os
import subprocess
from http.server import HTTPServer, BaseHTTPRequestHandler

WG_IFACE = os.environ.get("WG_INTERFACE", "wg0")
WG_DIR = "/etc/wireguard"
PEERS_FILE = os.path.join(WG_DIR, "peers.json")
WG_ADDRESS = os.environ.get("WG_ADDRESS", "10.88.0.2/24")
WG_MTU = os.environ.get("WG_MTU", "1420")
WG_LISTEN_PORT = os.environ.get("WG_LISTEN_PORT", "51820")


def _run(cmd):
    return subprocess.run(cmd, capture_output=True, text=True)


def load_peers():
    if os.path.exists(PEERS_FILE):
        with open(PEERS_FILE) as f:
            return json.load(f)
    return {}


def save_peers(peers):
    with open(PEERS_FILE, "w") as f:
        json.dump(peers, f, indent=2)
    apply_peers()


def ensure_interface():
    """Idempotent bring-up of the tunnel interface (wg-quick core, minus the
    parts that crash on this kernel/toolchain pairing)."""
    r = _run(["ip", "link", "show", WG_IFACE])
    if r.returncode != 0:
        a = _run(["ip", "link", "add", "dev", WG_IFACE, "type", "wireguard"])
        if a.returncode != 0:
            print(f"[peer-api] ip link add failed: {a.stderr.strip()}", flush=True)
            return False
    cur = _run(["ip", "-json", "addr", "show", "dev", WG_IFACE])
    try:
        addrs = json.loads(cur.stdout or "[]")
    except json.JSONDecodeError:
        addrs = []
    if not any(a.get("local") == WG_ADDRESS for a in addrs):
        _run(["ip", "addr", "add", WG_ADDRESS, "dev", WG_IFACE])
    u = _run(["ip", "link", "set", "mtu", WG_MTU, "up", "dev", WG_IFACE])
    if u.returncode != 0:
        print(f"[peer-api] ip link set failed: {u.stderr.strip()}", flush=True)
        return False
    return True


def render_conf(peers, privkey):
    """wg0.conf: setconf-compatible (NO Address line) + peers."""
    lines = [
        "[Interface]",
        f"PrivateKey = {privkey}",
        f"ListenPort = {WG_LISTEN_PORT}",
        "",
    ]
    for info in peers.values():
        lines.append("[Peer]")
        name = info.get("name", "")
        if name:
            lines.append(f"# {name}")
        lines.append(f"PublicKey = {info['publicKey']}")
        lines.append(f"AllowedIPs = {info.get('allowedIPs', '10.88.0.0/32')}")
        if info.get("persistentKeepalive"):
            lines.append(f"PersistentKeepalive = {info['persistentKeepalive']}")
        lines.append("")
    return "\n".join(lines)


def apply_peers():
    """Rebuild wg0.conf from peers.json and apply via `wg setconf`."""
    peers = load_peers()
    privkey_path = os.path.join(WG_DIR, "private.key")
    try:
        with open(privkey_path) as f:
            privkey = f.read().strip()
    except OSError as e:
        print(f"[peer-api] cannot read private key: {e}", flush=True)
        return False

    if not ensure_interface():
        return False

    wg_conf = os.path.join(WG_DIR, "wg0.conf")
    with open(wg_conf, "w") as f:
        f.write(render_conf(peers, privkey))

    result = _run(["wg", "setconf", WG_IFACE, wg_conf])
    if result.returncode != 0:
        print(f"[peer-api] wg setconf failed: {result.stderr.strip()}", flush=True)
        return False
    return True


class PeerHandler(BaseHTTPRequestHandler):
    def _send_json(self, code, data):
        body = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/peers":
            self._send_json(200, load_peers())
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        if self.path == "/peers":
            length = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(length)
            data = json.loads(body)

            pubkey = data.get("publicKey")
            if not pubkey:
                self._send_json(400, {"error": "publicKey required"})
                return

            peers = load_peers()
            peers[pubkey] = {
                "name": data.get("name", ""),
                "publicKey": pubkey,
                "allowedIPs": data.get("allowedIPs", "10.88.0.0/32"),
                "persistentKeepalive": data.get("persistentKeepalive", 25),
            }
            save_peers(peers)
            self._send_json(200, {"status": "added", "publicKey": pubkey})
        else:
            self.send_response(404)
            self.end_headers()

    def do_DELETE(self):
        if self.path.startswith("/peers/"):
            pubkey = self.path.rsplit("/", 1)[-1]
            peers = load_peers()
            if pubkey in peers:
                del peers[pubkey]
                save_peers(peers)
                self._send_json(200, {"status": "removed", "publicKey": pubkey})
            else:
                self._send_json(404, {"error": "peer not found"})
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, format, *args):
        print(f"[peer-api] {format % args}", flush=True)


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8081), PeerHandler).serve_forever()
