#!/usr/bin/env bash
set -euo pipefail
# Deploy the SAGI TRAINING / FOOTBALL IQ static shell to the domestic server and reload Caddy.
# Prerequisite: the training.sagisports.cn site block (see Caddyfile here) is already merged
# into the server's Caddyfile, and DNS training.sagisports.cn points to the server.
# Usage: SSH_TARGET=user@server [REMOTE_DIR=/srv/training] ./deploy.sh
SSH_TARGET="${SSH_TARGET:?set SSH_TARGET=user@your-server}"
REMOTE_DIR="${REMOTE_DIR:-/srv/training}"
cd "$(dirname "$0")/.."
FILES="index.html iq.html sw.js manifest.webmanifest icon.svg apple-touch-icon.png"
ssh "$SSH_TARGET" "mkdir -p '$REMOTE_DIR'"
for f in $FILES; do
  scp "$f" "$SSH_TARGET:$REMOTE_DIR/$f"
done
# Reload Caddy: existing docker container first, then a system service.
ssh "$SSH_TARGET" "docker exec sagi-local-china-caddy caddy reload --config /etc/caddy/Caddyfile 2>/dev/null || docker exec caddy caddy reload --config /etc/caddy/Caddyfile 2>/dev/null || sudo systemctl reload caddy"
echo "Deployed to $SSH_TARGET:$REMOTE_DIR — verify https://training.sagisports.cn/ and /iq.html"