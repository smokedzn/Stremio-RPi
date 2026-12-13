#!/bin/bash
# Removes the stremio systemd service. Add --purge to also delete the install directory.

CURRENT_USER="${SUDO_USER:-$(whoami)}"
USER_HOME="$(getent passwd "$CURRENT_USER" | cut -d: -f6)"
STREMIO_DIR="${STREMIO_DIR:-$USER_HOME/stremio}"

echo "Uninstalling Stremio..."

if systemctl is-active --quiet stremio.service; then
    echo "Stopping Stremio service..."
    sudo systemctl stop stremio.service
fi

if systemctl is-enabled --quiet stremio.service 2>/dev/null; then
    echo "Disabling Stremio service..."
    sudo systemctl disable stremio.service
fi

if [ -f /etc/systemd/system/stremio.service ]; then
    echo "Removing systemd service file..."
    sudo rm /etc/systemd/system/stremio.service
    sudo systemctl daemon-reload
fi

if [ "${1:-}" = "--purge" ] && [ -d "$STREMIO_DIR" ]; then
    echo "Removing $STREMIO_DIR..."
    rm -rf "$STREMIO_DIR"
fi

echo "Uninstallation complete!"
