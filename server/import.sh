#!/usr/bin/env bash
# Loads a folder from ./export.sh into this Duou, replacing its database and sandbox homes.
# Usage: ./import.sh path/to/duou-backup-<date>   (on a fresh clone, run it before starting the server).
set -euo pipefail
src=$(realpath "${1:?usage: ./import.sh path/to/duou-backup-folder}")
cd "$(dirname "$0")"
key() { grep -s '^DUOU_SECRET_KEY=' "$1" || true; }
if [[ ! -f .env ]]; then
  cp "$src/.env" .env
elif [[ $(key .env) != "$(key "$src/.env")" ]]; then
  echo "This .env has a different DUOU_SECRET_KEY than the backup: the saved secrets wouldn't open. Use the backup's .env (or copy its key over) and retry." >&2
  exit 1
fi
[[ -f firebase-service-account.json || ! -f $src/firebase-service-account.json ]] || cp "$src/firebase-service-account.json" .
docker compose build
docker compose stop server 2>/dev/null || true
docker compose up -d --wait db
docker compose exec -T db pg_restore -U duou -d duou --clean --if-exists --no-owner < "$src/db.dump"
docker compose run --rm --no-deps -T --entrypoint tar sandbox xzf - -C /home < "$src/homes.tgz"
docker compose up -d
echo "Imported. My Claude needs its login again on this machine: docker compose exec server bin/claude-login auth login"
