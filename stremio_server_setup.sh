#!/bin/bash
# Headless Stremio server setup for Raspberry Pi (Debian 12/13, aarch64/armv7/x86_64).
# Downloads the official server.js, installs node + ffmpeg from apt and generates a
# self-signed certificate. Run as a normal user (not root); sudo is used for apt only.
#
# Optional environment overrides:
#   STREMIO_SERVER_VERSION  server.js version to fetch (default below)
#   STREMIO_DIR             install directory (default: ~/stremio)
#   STREMIO_CERT_HOST       IP or hostname for the certificate (default: first LAN IP)

set -euo pipefail

STREMIO_SERVER_VERSION="${STREMIO_SERVER_VERSION:-v4.21.1}"
STREMIO_DIR="${STREMIO_DIR:-$HOME/stremio}"
SERVER_URL="https://dl.strem.io/server/${STREMIO_SERVER_VERSION}/desktop/server.js"

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this script as a normal user, not root." >&2
    exit 1
fi

ARCH="$(uname -m)"
case "$ARCH" in
    aarch64|armv7l|x86_64) echo "Detected architecture: $ARCH" ;;
    *) echo "Unsupported architecture: $ARCH" >&2; exit 1 ;;
esac

echo "Installing packages..."
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs ffmpeg openssl curl ca-certificates

NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
echo "Node.js major version: $NODE_MAJOR"
if [ "$NODE_MAJOR" -lt 18 ]; then
    echo "Node.js 18 or newer is required, found $NODE_MAJOR." >&2
    exit 1
fi

mkdir -p "$STREMIO_DIR/certificates"

echo "Downloading server.js $STREMIO_SERVER_VERSION..."
curl --proto '=https' --tlsv1.2 -fsSL "$SERVER_URL" -o "$STREMIO_DIR/server.js.new"
mv "$STREMIO_DIR/server.js.new" "$STREMIO_DIR/server.js"
echo "$STREMIO_SERVER_VERSION" > "$STREMIO_DIR/server_version.txt"

CERT_HOST="${STREMIO_CERT_HOST:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
CERT_HOST="${CERT_HOST:-localhost}"

if [ ! -f "$STREMIO_DIR/certificates/stremio.key" ]; then
    echo "Generating self-signed certificate for $CERT_HOST..."
    if [[ "$CERT_HOST" =~ ^[0-9.]+$ ]]; then
        SAN="IP:${CERT_HOST},DNS:localhost,IP:127.0.0.1"
    else
        SAN="DNS:${CERT_HOST},DNS:localhost,IP:127.0.0.1"
    fi
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
        -keyout "$STREMIO_DIR/certificates/stremio.key" \
        -out "$STREMIO_DIR/certificates/stremio.cert" \
        -subj "/CN=${CERT_HOST}" \
        -addext "subjectAltName=${SAN}"
    chmod 600 "$STREMIO_DIR/certificates/stremio.key"
else
    echo "Certificate already exists, keeping it."
fi

# Make the server's HTTPS listener use our certificate.
# This matches an exact line in server.js. If a new server version changes that
# line, the patch is skipped with a warning and the HTTP port (11470) still works.
PATTERN='var sserver = https.createServer(app);'
if grep -qF "$PATTERN" "$STREMIO_DIR/server.js"; then
    KEY="$STREMIO_DIR/certificates/stremio.key"
    CERT="$STREMIO_DIR/certificates/stremio.cert"
    REPLACEMENT="var sserver = https.createServer((function(){ try { var fs = require('fs'); return { key: fs.readFileSync('${KEY}', 'utf8'), cert: fs.readFileSync('${CERT}', 'utf8') }; } catch (e) { console.error('Failed to load SSL cert:', e); return {}; } })(), app);"
    # Use awk with index() so the replacement text is never interpreted as a regex.
    awk -v pat="$PATTERN" -v rep="$REPLACEMENT" '
        { i = index($0, pat); if (i) { $0 = substr($0, 1, i - 1) rep substr($0, i + length(pat)) } print }
    ' "$STREMIO_DIR/server.js" > "$STREMIO_DIR/server.js.patched"
    mv "$STREMIO_DIR/server.js.patched" "$STREMIO_DIR/server.js"
    echo "HTTPS patch applied."
else
    echo "WARNING: HTTPS patch target not found in server.js $STREMIO_SERVER_VERSION." >&2
    echo "         HTTP on port 11470 will work; HTTPS on 12470 uses the server default." >&2
fi

echo "Verifying server.js parses..."
node --check "$STREMIO_DIR/server.js"

echo "Setup complete. Install the service next:"
echo "  sudo bash stremio-service-systemd-installer.sh"
