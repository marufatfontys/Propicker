#!/usr/bin/env bash
set -euo pipefail

TUNNEL_URL="$(journalctl -u picker-tunnel.service -n 80 --no-pager 2>/dev/null | grep -Eo 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' | tail -n 1 || true)"
if [ -z "$TUNNEL_URL" ]; then
  echo "No trycloudflare.com URL found yet. Check: journalctl -u picker-tunnel.service -n 30 --no-pager"
  exit 1
fi
echo "Dashboard:  ${TUNNEL_URL}"
echo "Scan Codes: ${TUNNEL_URL}/scan_sheet.html"
