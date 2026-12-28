#!/usr/bin/env bash
# Turns on automatic backend updates for the stack in /opt/serverhelm.
# Usage, from a copy of the deploy/ directory: sudo bash install-updater.sh ghcr.io/<owner>/serverhelm-backend:latest
set -euo pipefail
image=${1:?image name, e.g. ghcr.io/<owner>/serverhelm-backend:latest}
src=$(cd "$(dirname "$0")" && pwd)
root=/opt/serverhelm
env="$root/.env.production"
[ -f "$env" ] || { echo "$env not found" >&2; exit 1; }

# Fail before changing anything when the image cannot be pulled (e.g. the package is still private).
docker pull --quiet "$image"

# Keep a protocol that was written straight into the old compose file.
if grep -q 'TUNNEL_TRANSPORT_PROTOCOL: http2' "$root/deploy/docker-compose.yml" &&
  ! grep -q '^TUNNEL_TRANSPORT_PROTOCOL=' "$env"; then
  printf '\nTUNNEL_TRANSPORT_PROTOCOL=http2\n' >> "$env"
fi
sed -i '/^BACKEND_IMAGE=/d' "$env"
printf '\nBACKEND_IMAGE=%s\n' "$image" >> "$env"

install -m 0644 "$src/docker-compose.yml" "$root/deploy/docker-compose.yml"
install -m 0755 "$src/update.sh" "$root/deploy/update.sh"
install -m 0644 "$src/serverhelm-update.service" "$src/serverhelm-update.timer" /etc/systemd/system/
systemctl daemon-reload
systemctl start serverhelm-update.service
systemctl enable --now serverhelm-update.timer
echo "Automatic updates are on. Log: journalctl -u serverhelm-update"
