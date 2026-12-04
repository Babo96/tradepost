#!/usr/bin/env bash
# Dump the TradePost Postgres database through kubectl and gzip it locally.
# No secrets are read from or written to this file; the pod is expected to use
# local/peer auth, or set PGPASSWORD in the environment for the remote session.
set -euo pipefail

NAMESPACE="${NAMESPACE:-tradepost}"
POD="${POD:-tradepost-postgres-0}"
CONTAINER="${CONTAINER:-}"
DB_NAME="${DB_NAME:-tradepost}"
DB_USER="${DB_USER:-tradepost}"
BACKUP_DIR="${BACKUP_DIR:-./backups}"
KUBECTL="${KUBECTL:-kubectl}"
DATE_FORMAT="${DATE_FORMAT:-%Y%m%d-%H%M%S}"

if ! command -v "$KUBECTL" >/dev/null 2>&1; then
  echo "error: $KUBECTL not found in PATH" >&2
  exit 1
fi
if ! command -v gzip >/dev/null 2>&1; then
  echo "error: gzip not found in PATH" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
timestamp="$(date +"$DATE_FORMAT")"
target="$BACKUP_DIR/${DB_NAME}-${timestamp}.sql.gz"
tmp="$target.partial"

container_arg=()
if [[ -n "$CONTAINER" ]]; then
  container_arg=(-c "$CONTAINER")
fi

echo "backup: namespace=$NAMESPACE pod=$POD db=$DB_NAME user=$DB_USER"
echo "backup: writing $target"

# pg_dump writes plain SQL to stdout; gzip runs on the operator machine.
cleanup() {
  rm -f "$tmp"
}
trap cleanup EXIT
"$KUBECTL" exec -n "$NAMESPACE" "${container_arg[@]}" "$POD" -- \
  pg_dump --clean --if-exists --no-owner --no-privileges -U "$DB_USER" -d "$DB_NAME" \
  | gzip -9 >"$tmp"

if [[ ! -s "$tmp" ]]; then
  echo "error: backup is empty" >&2
  exit 1
fi
if ! gzip -t "$tmp"; then
  echo "error: backup failed gzip integrity check" >&2
  exit 1
fi

mv "$tmp" "$target"
trap - EXIT
echo "backup: ok $(du -h "$target" | cut -f1) $target"
