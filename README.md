# Stremio-RPi

Headless Stremio server for a Raspberry Pi, intended as a home server for other devices on the local network.

Tested target: Raspberry Pi CM4, Debian 13 (trixie), aarch64. Also supports armv7l and x86_64.

## Files

| File | Description |
|------|-------------|
| `stremio_server_setup.sh` | Installs node and ffmpeg, downloads `server.js`, generates a certificate |
| `stremio-service-systemd-installer.sh` | Installs and starts the systemd service |
| `uninstall.sh` | Removes the service (`--purge` also deletes `~/stremio`) |

## Installation

```bash
git clone -b developement https://github.com/smokedzn/Stremio-RPi.git
cd Stremio-RPi
bash stremio_server_setup.sh
sudo bash stremio-service-systemd-installer.sh
```

The setup script is non-interactive. Options (environment variables):

| Variable | Default | Meaning |
|----------|---------|---------|
| `STREMIO_SERVER_VERSION` | `v4.21.1` | Server version fetched from `dl.strem.io` |
| `STREMIO_DIR` | `~/stremio` | Install directory |
| `STREMIO_APPDATA` | `~/.stremio-server` | Server app data directory (holds `httpsCert.json`) |
| `STREMIO_CERT_HOST` | first LAN IP | IP or hostname placed in the certificate |

## Usage

- HTTP: `http://<pi-ip>:11470`
- HTTPS: `https://<pi-ip>:12470` (self-signed certificate, accept the browser warning)

Service control:

```bash
sudo systemctl status stremio
journalctl -u stremio -f
```

## Troubleshooting

- **Server shows "Error" or "streaming server might be offline" in the web app:** use the HTTPS address (`https://<pi-ip>:12470`) as the streaming server URL. Open that address once in the browser and accept the certificate warning first. The plain HTTP port cannot be used from the HTTPS web app.
- **Requests fail with `net::ERR_BLOCKED_BY_CLIENT` in the browser console:** an ad or tracker blocker (for example uBlock Origin) is blocking requests to the server. Disable it for `app.strem.io`.
- **Chrome asks for local network access:** allow it for `app.strem.io`, otherwise the page cannot reach the Pi.
- Leave "Enable remote HTTPS connections" disabled in the app. The server uses the certificate in `~/.stremio-server/httpsCert.json`.

## Updating the server version

```bash
STREMIO_SERVER_VERSION=vX.Y.Z bash stremio_server_setup.sh
sudo systemctl restart stremio
```

HTTPS: `server.js` loads `~/.stremio-server/httpsCert.json` and only requests a certificate from Stremio's API when that file is missing or expired and a logged-in client supplies an auth key. The setup script writes a self-signed certificate (valid 10 years) into that file, so `server.js` is not modified. Re-running the setup keeps a certificate that is valid for 30+ days.

## Uninstall

```bash
bash uninstall.sh          # keep ~/stremio
bash uninstall.sh --purge  # delete ~/stremio too
```

## Planned

- Single outgoing IP for debrid services: all local devices stream through the Pi so the debrid provider only sees one client.
