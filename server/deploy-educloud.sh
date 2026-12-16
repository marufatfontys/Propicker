#!/usr/bin/env bash
set -euo pipefail

# One-command setup for Fontys EduCloud Ubuntu VM (no custom domain needed!)
# Installs Node.js 24 + cloudflared, registers systemd services, and prints your HTTPS URL.

SERVER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_USER="${SUDO_USER:-$USER}"
ARCH="$(dpkg --print-architecture)"

echo "=== [1/5] Checking Node.js (>=22 required for built-in SQLite) ==="
NEED_NODE=1
if command -v node >/dev/null 2>&1; then
  NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
  if [ "$NODE_MAJOR" -ge 22 ]; then
    echo "Node.js $(node -v) already installed."
    NEED_NODE=0
  fi
fi

if [ "$NEED_NODE" -eq 1 ]; then
  echo "Installing Node.js 24 LTS..."
  sudo apt-get update -y
  sudo apt-get install -y ca-certificates curl gnupg
  curl -fsSL https://deb.nodesource.com/setup_24.x | sudo -E bash -
  sudo apt-get install -y nodejs
fi

echo "=== [2/5] Checking cloudflared ==="
if ! command -v cloudflared >/dev/null 2>&1; then
  echo "Installing cloudflared (${ARCH})..."
  TMP_DEB="/tmp/cloudflared.deb"
  curl -fsSL "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${ARCH}.deb" -o "$TMP_DEB"
  sudo dpkg -i "$TMP_DEB"
  rm -f "$TMP_DEB"
else
  echo "cloudflared already installed: $(cloudflared --version)"
fi

echo "=== [3/5] Installing Node server dependencies ==="
cd "$SERVER_DIR"
npm install --omit=dev

NODE_BIN="$(command -v node)"
CF_BIN="$(command -v cloudflared)"

echo "=== [4/5] Configuring systemd services (picker-server & picker-tunnel) ==="
sudo tee /etc/systemd/system/picker-server.service >/dev/null <<EOF
[Unit]
Description=Wearable Order-Picking Cloud Server (Express + SQLite)
After=network.target

[Service]
Type=simple
User=${RUN_USER}
WorkingDirectory=${SERVER_DIR}
Environment=PORT=8000
Environment=HOST=0.0.0.0
Environment=HEARTBEAT_TIMEOUT_MS=8000
ExecStart=${NODE_BIN} ${SERVER_DIR}/src/index.js
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

sudo tee /etc/systemd/system/picker-tunnel.service >/dev/null <<EOF
[Unit]
Description=Cloudflare Quick Tunnel for Picker Server
After=network-online.target picker-server.service
Wants=network-online.target

[Service]
Type=simple
User=${RUN_USER}
ExecStart=${CF_BIN} tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:8000
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now picker-server.service
sudo systemctl restart picker-server.service
sudo systemctl enable --now picker-tunnel.service
sudo systemctl restart picker-tunnel.service

echo "=== [5/5] Waiting for Cloudflare Tunnel registration (HTTP/2) ==="
TUNNEL_URL=""
TUNNEL_READY=0
for _ in $(seq 1 30); do
  LOGS="$(journalctl -u picker-tunnel.service -n 60 --no-pager 2>/dev/null || true)"
  TUNNEL_URL="$(echo "$LOGS" | grep -Eo 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' | tail -n 1 || true)"
  if [ -n "$TUNNEL_URL" ] && echo "$LOGS" | grep -q "Registered tunnel connection"; then
    TUNNEL_READY=1
    break
  fi
  sleep 1
done

echo ""
echo "======================================================================"
echo "  Local API health: $(curl -sS http://127.0.0.1:8000/api/health || echo 'starting...')"
if [ "$TUNNEL_READY" -eq 1 ] && [ -n "$TUNNEL_URL" ]; then
  echo "  DEPLOY COMPLETE! (Tunnel registered via HTTP/2)"
  echo ""
  echo "  LIVE DASHBOARD URL:   ${TUNNEL_URL}"
  echo "  QR / BARCODE SHEET:   ${TUNNEL_URL}/scan_sheet.html"
  echo ""
  echo "  Next: Join ESP32 Wi-Fi 'ProGlove-Picker' (pick1234), open"
  echo "        http://192.168.4.1/ and paste the LIVE DASHBOARD URL above."
else
  echo "  WARNING: Tunnel did not finish registering yet."
  echo "  Recent cloudflared logs:"
  journalctl -u picker-tunnel.service -n 20 --no-pager || true
fi
echo "======================================================================"
