#!/usr/bin/env bash
# Nightly backup: database dump + PDF storage, 30-day retention.
#   cron:  30 2 * * *  /path/to/backend/tools/backup.sh >> /var/log/vs_backup.log 2>&1
# Uses BACKUP_DB_USER / BACKUP_DB_PASS from .env (a read-only account, see README), not the API account.
set -euo pipefail
cd "$(dirname "$0")/.."
ENV_FILE="${VS_ENV_FILE:-.env}"
[ -f "$ENV_FILE" ] || { echo "missing $ENV_FILE" >&2; exit 2; }
env_get() { grep -E "^$1=" "$ENV_FILE" | head -1 | cut -d= -f2- | sed -E 's/[[:space:]]+#.*$//; s/^["'\'']//; s/["'\'']$//'; }

DB_HOST=$(env_get DB_HOST); DB_PORT=$(env_get DB_PORT); DB_NAME=$(env_get DB_NAME)
USER_=$(env_get BACKUP_DB_USER); PASS_=$(env_get BACKUP_DB_PASS)
STORAGE=$(env_get STORAGE_PATH); STORAGE=${STORAGE:-storage/pdfs}
DEST=$(env_get BACKUP_DIR); DEST=${DEST:-backups}
DUMP=${MYSQLDUMP_BIN:-$(command -v mysqldump || command -v mariadb-dump)}
[ -n "$USER_" ] || { echo "BACKUP_DB_USER is not set in .env" >&2; exit 2; }

umask 077
mkdir -p "$DEST"
STAMP=$(date -u +%Y%m%d_%H%M%S)
CNF=$(mktemp); trap 'rm -f "$CNF"' EXIT      # password stays out of the process list
printf '[client]\nuser=%s\npassword=%s\nhost=%s\nport=%s\n' "$USER_" "$PASS_" "${DB_HOST:-127.0.0.1}" "${DB_PORT:-3306}" > "$CNF"

"$DUMP" --defaults-extra-file="$CNF" --single-transaction --routines --no-tablespaces \
        --default-character-set=utf8mb4 "$DB_NAME" | gzip > "$DEST/db_$STAMP.sql.gz"
tar -czf "$DEST/pdfs_$STAMP.tar.gz" -C "$STORAGE" .
( cd "$DEST" && sha256sum "db_$STAMP.sql.gz" "pdfs_$STAMP.tar.gz" > "SHA256_$STAMP.txt" )
find "$DEST" -type f \( -name 'db_*' -o -name 'pdfs_*' -o -name 'SHA256_*' \) -mtime +30 -delete
echo "backup ok: $DEST/db_$STAMP.sql.gz + pdfs_$STAMP.tar.gz"
