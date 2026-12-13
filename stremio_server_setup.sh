#!/bin/bash
# Headless Stremio server setup for Raspberry Pi (Debian 12/13, aarch64/armv7/x86_64).
# Downloads the official server.js, installs node + ffmpeg from apt and generates a
# self-signed certificate. Run as a normal user (not root); sudo is used for apt only.
#
# Optional environment overrides:
#   STREMIO_SERVER_VERSION  server.js version to fetch (default below)
#   STREMIO_DIR             install directory (default: ~/stremio)
#   STREMIO_APPDATA         server app data dir (default: ~/.stremio-server)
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

mkdir -p "$STREMIO_DIR"

echo "Downloading server.js $STREMIO_SERVER_VERSION..."
curl --proto '=https' --tlsv1.2 -fsSL "$SERVER_URL" -o "$STREMIO_DIR/server.js.new"
mv "$STREMIO_DIR/server.js.new" "$STREMIO_DIR/server.js"
echo "$STREMIO_SERVER_VERSION" > "$STREMIO_DIR/server_version.txt"

# HTTPS: server.js reads <app data>/httpsCert.json (key, cert, notBefore, notAfter) and only
# asks Stremio's API for a certificate when that file is missing or expired and a logged-in
# client supplied an authKey. We seed the file with a self-signed certificate instead.
APPDATA_DIR="${STREMIO_APPDATA:-$HOME/.stremio-server}"
CERT_JSON="$APPDATA_DIR/httpsCert.json"
CERT_HOST="${STREMIO_CERT_HOST:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
CERT_HOST="${CERT_HOST:-localhost}"

mkdir -p "$APPDATA_DIR"
if [ -f "$CERT_JSON" ] && node -e '
    const j = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
    process.exit(new Date(j.notAfter) > new Date(Date.now() + 30 * 864e5) ? 0 : 1);
' "$CERT_JSON" 2>/dev/null; then
    echo "Valid certificate already present in $CERT_JSON, keeping it."
else
    echo "Generating self-signed certificate for $CERT_HOST..."
    if [[ "$CERT_HOST" =~ ^[0-9.]+$ ]]; then
        SAN="IP:${CERT_HOST},DNS:localhost,IP:127.0.0.1"
    else
        SAN="DNS:${CERT_HOST},DNS:localhost,IP:127.0.0.1"
    fi
    TMP_DIR="$(mktemp -d)"
    trap 'rm -rf "$TMP_DIR"' EXIT
    openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
        -keyout "$TMP_DIR/key.pem" -out "$TMP_DIR/cert.pem" \
        -subj "/CN=${CERT_HOST}" -addext "subjectAltName=${SAN}" 2>/dev/null
    node -e '
        const fs = require("fs"), { X509Certificate } = require("crypto");
        const [dir, host, out] = process.argv.slice(1);
        const cert = fs.readFileSync(dir + "/cert.pem", "utf8");
        const x = new X509Certificate(cert);
        fs.writeFileSync(out, JSON.stringify({
            domain: host,
            key: fs.readFileSync(dir + "/key.pem", "utf8"),
            cert: cert,
            notBefore: new Date(x.validFrom).toISOString(),
            notAfter: new Date(x.validTo).toISOString()
        }), { mode: 0o600 });
    ' "$TMP_DIR" "$CERT_HOST" "$CERT_JSON"
    chmod 600 "$CERT_JSON"
    echo "Certificate written to $CERT_JSON"
fi

echo "Verifying server.js parses..."
node --check "$STREMIO_DIR/server.js"

echo "Setup complete. Install the service next:"
echo "  sudo bash stremio-service-systemd-installer.sh"
