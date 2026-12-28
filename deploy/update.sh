#!/usr/bin/env bash
# Pulls the published backend image and restarts the backend when it changed.
# Run by serverhelm-update.timer; see docs/12, Otomatik güncelleme.
set -euo pipefail
cd "$(dirname "$0")/.."

image=$(sed -n 's/^BACKEND_IMAGE=//p' .env.production | tail -n 1)
[ -n "$image" ] || { echo "BACKEND_IMAGE is not set in .env.production" >&2; exit 1; }
compose=(docker compose --env-file .env.production -f deploy/docker-compose.yml)

previous="${image%:*}:previous"
container=$("${compose[@]}" ps -a -q backend)
running=""
if [ -n "$container" ]; then
  running=$(docker inspect -f '{{.Image}}' "$container")
  # Keep a tag on it: an image that loses its last tag can be removed by the pull.
  # If it is already gone by name, the tag set after the last good update remains.
  [ "$running" = "$(cat backups/failed-image 2>/dev/null || true)" ] ||
    docker tag "$running" "$previous" 2>/dev/null || true
fi
"${compose[@]}" pull --quiet backend
latest=$(docker image inspect -f '{{.Id}}' "$image")
[ "$latest" != "$running" ] || exit 0

umask 077
mkdir -p backups
# An image that failed once is not retried, so its restarts cannot push the good backups out.
[ "$latest" != "$(cat backups/failed-image 2>/dev/null || true)" ] || exit 0

backup="backups/before-update-$(date +%Y%m%d-%H%M%S).dump"
"${compose[@]}" up -d --wait postgres
# A failed dump must not look like a backup.
"${compose[@]}" exec -T postgres pg_dump -U serverhelm -Fc serverhelm > "$backup.part"
mv "$backup.part" "$backup"
ls -1t backups/before-update-*.dump | tail -n +6 | xargs -r rm --

if "${compose[@]}" up -d --no-build --wait --wait-timeout 180 backend; then
  docker tag "$image" "$previous"
  echo "Backend updated. Backup taken before it: $backup"
  exit 0
fi

echo "$latest" > backups/failed-image
echo "The new image did not become healthy. Database backup: $backup" >&2
if [ -n "$running" ]; then
  docker tag "$previous" "$image"
  "${compose[@]}" up -d --no-build --wait --wait-timeout 180 backend
  echo "The previous image is running again." >&2
fi
exit 1
