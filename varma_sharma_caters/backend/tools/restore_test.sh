#!/usr/bin/env bash
# Proves the newest backup can be restored. Restores into a THROWAWAY database and a temp folder,
# checks the tables, then re-verifies every PDF's SHA-256. Your live data is never touched.
#   MYSQL_ARGS="-u root -pSECRET" tools/restore_test.sh            (needs CREATE/DROP DATABASE rights)
set -euo pipefail
cd "$(dirname "$0")/.."
ENV_FILE="${VS_ENV_FILE:-.env}"
env_get() { grep -E "^$1=" "$ENV_FILE" | head -1 | cut -d= -f2- | sed -E 's/[[:space:]]+#.*$//; s/^["'\'']//; s/["'\'']$//'; }
DEST=$(env_get BACKUP_DIR); DEST=${DEST:-backups}
MYSQL=${MYSQL_BIN:-$(command -v mysql || command -v mariadb)}
ARGS=${MYSQL_ARGS:-}
TMPDB=vs_restore_test_tmp
DB=$(ls -1t "$DEST"/db_*.sql.gz | head -1); STAMP=${DB##*db_}; STAMP=${STAMP%.sql.gz}
PDFS="$DEST/pdfs_$STAMP.tar.gz"
WORK=$(mktemp -d); trap 'rm -rf "$WORK"; $MYSQL $ARGS -e "DROP DATABASE IF EXISTS $TMPDB" 2>/dev/null || true' EXIT
FAIL=0
ok()  { echo "  PASS  $1"; }
bad() { echo "  FAIL  $1"; FAIL=1; }

echo "Testing backup $STAMP"
( cd "$DEST" && sha256sum -c "SHA256_$STAMP.txt" >/dev/null 2>&1 ) && ok "backup files match their checksums" || bad "checksum mismatch"

$MYSQL $ARGS -e "DROP DATABASE IF EXISTS $TMPDB; CREATE DATABASE $TMPDB CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
gunzip -c "$DB" | sed -E 's/DEFINER=`[^`]+`@`[^`]+`//' | $MYSQL $ARGS --default-character-set=utf8mb4 "$TMPDB" && ok "database dump restores" || bad "database restore failed"

count() { $MYSQL $ARGS -N -B "$TMPDB" -e "$1"; }
[ "$(count "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$TMPDB'")" -ge 12 ] && ok "11 tables + view present" || bad "tables missing"
echo "  INFO  users=$(count 'SELECT COUNT(*) FROM users') events=$(count 'SELECT COUNT(*) FROM events') pdfs=$(count 'SELECT COUNT(*) FROM event_pdfs')"

mkdir -p "$WORK/pdfs"; tar -xzf "$PDFS" -C "$WORK/pdfs" && ok "PDF archive extracts" || bad "PDF archive broken"
BAD=0
while IFS=$'\t' read -r path sha; do
  [ "$(sha256sum "$WORK/pdfs/$path" 2>/dev/null | cut -d' ' -f1)" = "$sha" ] || { BAD=$((BAD+1)); echo "        mismatch: $path"; }
done < <(count "SELECT file_path, sha256 FROM event_pdfs")
[ "$BAD" -eq 0 ] && ok "every PDF matches its recorded SHA-256" || bad "$BAD PDF(s) missing or damaged"

[ "$FAIL" -eq 0 ] && echo "RESTORE TEST PASSED" || { echo "RESTORE TEST FAILED"; exit 1; }
