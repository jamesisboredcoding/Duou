#!/usr/bin/env bash
# Packs up this Duou to move it to another machine: the database, every account's sandbox home,
# and .env + the Firebase key (.env holds DUOU_SECRET_KEY: without it the saved secrets can't be opened).
# Usage: ./export.sh [folder]   (default: duou-backup-<date> here). Load it with ./import.sh on the other side.
set -euo pipefail
cd "$(dirname "$0")"
out=${1:-duou-backup-$(date +%F)}
mkdir -p "$out" && chmod 700 "$out"
docker compose up -d --wait db
docker compose exec -T db pg_dump -U duou -Fc duou > "$out/db.dump"
docker compose run --rm --no-deps -T --entrypoint tar sandbox czf - -C /home . > "$out/homes.tgz"
cp .env "$out/.env"
[[ -f firebase-service-account.json ]] && cp firebase-service-account.json "$out/"
chmod 600 "$out"/* "$out/.env"
echo "Exported to $(realpath "$out"). It holds your keys and passwords: copy it over privately (scp, USB), not through git."
