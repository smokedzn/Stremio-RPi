#!/bin/bash
# Installs and starts the stremio systemd service. Run with: sudo bash stremio-service-systemd-installer.sh

set -euo pipefail

SERVICE_NAME="stremio.service"
SERVICE_PATH="/etc/systemd/system/$SERVICE_NAME"

# Original user, even when run through sudo
CURRENT_USER="${SUDO_USER:-$(whoami)}"
if [ "$CURRENT_USER" = "root" ]; then
    echo "Run with sudo from a normal user account, not as root directly." >&2
    exit 1
fi
USER_HOME="$(getent passwd "$CURRENT_USER" | cut -d: -f6)"
STREMIO_DIR="${STREMIO_DIR:-$USER_HOME/stremio}"

NODE_PATH="$(command -v node || true)"
FFMPEG_PATH="$(command -v ffmpeg || true)"
FFPROBE_PATH="$(command -v ffprobe || true)"

for item in "node:$NODE_PATH" "ffmpeg:$FFMPEG_PATH" "ffprobe:$FFPROBE_PATH"; do
    if [ -z "${item#*:}" ]; then
        echo "Error: ${item%%:*} not found. Run stremio_server_setup.sh first." >&2
        exit 1
    fi
done

if [ ! -f "$STREMIO_DIR/server.js" ]; then
    echo "Error: $STREMIO_DIR/server.js not found. Run stremio_server_setup.sh first." >&2
    exit 1
fi

echo "Creating $SERVICE_PATH..."
cat > "$SERVICE_PATH" <<EOL
[Unit]
Description=Stremio Server
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=$NODE_PATH $STREMIO_DIR/server.js
WorkingDirectory=$STREMIO_DIR
Environment=NODE_ENV=production
Environment=FFMPEG_BIN=$FFMPEG_PATH
Environment=FFPROBE_BIN=$FFPROBE_PATH
Restart=always
RestartSec=5
User=$CURRENT_USER
Group=$CURRENT_USER

[Install]
WantedBy=multi-user.target
EOL

systemctl daemon-reload
systemctl enable "$SERVICE_NAME"
systemctl restart "$SERVICE_NAME"
sleep 2
systemctl status "$SERVICE_NAME" --no-pager || true

echo "Done. HTTP: http://<pi-ip>:11470  HTTPS: https://<pi-ip>:12470"
