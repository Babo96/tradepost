#!/usr/bin/env bash
# Restore a gzip-compressed pg_dump produced by backup.sh through kubectl.
# This is destructive: it replaces objects in the target database. It requires
# CONFIRM=yes so accidental runs are impossible.
set -euo pipefail

NAMESPACE="${NAMESPACE:-tradepost}"
POD="${POD:-tradepost-postgres-0}"
CONTAINER="${CONTAINER:-}"
DB_NAME="${DB_NAME:-tradepost}"
DB_USER="${DB_USER:-tradepost}"
KUBECTL="${KUBECTL:-kubectl}"
FILE="${1:-${BACKUP_FILE:-}}"

usage() {
  echo "usage: CONFIRM=yes $0 <backup.sql.gz>" >&2
  echo "env: NAMESPACE POD CONTAINER DB_NAME DB_USER KUBECTL" >&2
  exit 1
}

if [[ -z "$FILE" ]]; then
  usage
fi
if [[ ! -f "$FILE" ]]; then
  echo "error: backup not found: $FILE" >&2
  exit 1
fi
if ! command -v "$KUBECTL" >/dev/null 2>&1; then
  echo "error: $KUBECTL not found in PATH" >&2
  exit 1
fi
if ! gzip -t "$FILE"; then
  echo "error: $FILE is not a valid gzip archive" >&2
  exit 1
fi
if [[ "${CONFIRM:-}" != "yes" ]]; then
  echo "refusing to restore without CONFIRM=yes" >&2
  echo "target: namespace=$NAMESPACE pod=$POD db=$DB_NAME" >&2
  exit 1
fi

container_arg=()
if [[ -n "$CONTAINER" ]]; then
  container_arg=(-c "$CONTAINER")
fi

echo "restore: namespace=$NAMESPACE pod=$POD db=$DB_NAME user=$DB_USER"
echo "restore: source=$FILE"
echo "restore: this replaces data in $DB_NAME"

# ON_ERROR_STOP makes a failed statement abort the restore instead of leaving a
# half-applied database. The dump is plain SQL (pg_dump default).
gunzip -c "$FILE" | "$KUBECTL" exec -i -n "$NAMESPACE" "${container_arg[@]}" "$POD" -- \
  psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d "$DB_NAME"

echo "restore: done"
