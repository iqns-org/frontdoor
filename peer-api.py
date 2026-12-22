#!/usr/bin/env python3
"""
peer-api.py — HTTP API for managing WireGuard peers on the frontdoor.

Endpoints:
  GET  /peers              — list all peers
  POST /peers              — add a peer (JSON: publicKey, name, allowedIPs, persistentKeepalive)
  DELETE /peers/<pubkey>   — remove a peer

The peer list is persisted to /etc/wireguard/peers.json and applied to
wg0 via `wg setconf` on every change.
"""

import json
import os
import subprocess
from http.server import HTTPServer, BaseHTTPRequestHandler

WG_IFACE = os.environ.get("WG_INTERFACE", "wg0")
WG_DIR = "/etc/wireguard"
PEERS_FILE = os.path.join(WG_DIR, "peers.json")


def load_peers():
    if os.path.exists(PEERS_FILE):
        with open(PEERS_FILE) as f:
            return json.load(f)
    return {}


def save_peers(peers):
    with open(PEERS_FILE, "w") as f:
        json.dump(peers, f, indent=2)
    apply_peers()


def apply_peers():
    """Rebuild wg0.conf from peers.json and apply via `wg setconf`."""
    peers = load_peers()
    privkey_path = os.path.join(WG_DIR, "private.key")
    with open(privkey_path) as f:
        privkey = f.read().strip()

    lines = [
        "[Interface]",
        f"PrivateKey = {privkey}",
        f"ListenPort = {os.environ.get('WG_LISTEN_PORT', '51820')}",
        f"Address = {os.environ.get('WG_ADDRESS', '10.88.0.2/24')}",
        "",
    ]

    for name, info in peers.items():
        lines.append("[Peer]")
        lines.append(f"# {info.get('name', '')}")
        lines.append(f"PublicKey = {info['publicKey']}")
        lines.append(f"AllowedIPs = {info.get('allowedIPs', '10.88.0.0/32')}")
        if info.get("persistentKeepalive"):
            lines.append(f"PersistentKeepalive = {info['persistentKeepalive']}")
        lines.append("")

    wg_conf = os.path.join(WG_DIR, "wg0.conf")
    with open(wg_conf, "w") as f:
        f.write("\n".join(lines))

    result = subprocess.run(
        ["wg", "setconf", WG_IFACE, wg_conf],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print(f"[peer-api] wg setconf failed: {result.stderr}", flush=True)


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
