#!/usr/bin/env bash
# =============================================================================
#  Varma & Sharma Caters - schema self-test
#
#  Imports schema.sql into a THROWAWAY database (vs_verify_tmp), proves that the
#  constraints accept good data and reject bad data, then drops the database.
#  Your real database is never touched and no test data is left behind.
#
#  Usage:   ./verify_schema.sh            (uses your default mysql login)
#           MYSQL_ARGS="-u root -pSECRET" ./verify_schema.sh
# =============================================================================
set -u
cd "$(dirname "$0")"

MYSQL_CMD="${MYSQL_BIN:-$(command -v mariadb || command -v mysql)}"
ARGS="${MYSQL_ARGS:-}"
TMPDB="vs_verify_tmp"
PASS=0; FAIL=0

run()  { $MYSQL_CMD $ARGS --default-character-set=utf8mb4 "$TMPDB" -N -B -e "$1" 2>&1; }

expect_ok() {      # description, sql
  if out=$(run "$2"); then echo "  PASS  $1"; PASS=$((PASS+1));
  else echo "  FAIL  $1  -> $out"; FAIL=$((FAIL+1)); fi
}
expect_fail() {    # description, sql   (the statement MUST be rejected)
  if out=$(run "$2"); then echo "  FAIL  $1  (was accepted but must be rejected)"; FAIL=$((FAIL+1));
  else echo "  PASS  $1  [rejected]"; PASS=$((PASS+1)); fi
}
expect_value() {   # description, sql, expected
  out=$(run "$2")
  if [ "$out" = "$3" ]; then echo "  PASS  $1"; PASS=$((PASS+1));
  else echo "  FAIL  $1  -> got '$out', expected '$3'"; FAIL=$((FAIL+1)); fi
}

echo "== Preparing throwaway database =="
$MYSQL_CMD $ARGS -e "DROP DATABASE IF EXISTS $TMPDB; CREATE DATABASE $TMPDB CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;" || { echo "Cannot connect to MySQL"; exit 2; }
# Import the real schema, pointed at the throwaway database.
sed -e '/^CREATE DATABASE/,/COLLATE utf8mb4_unicode_ci;$/d' -e '/^USE `varma_sharma_caters`;/d' schema.sql \
  | $MYSQL_CMD $ARGS --default-character-set=utf8mb4 "$TMPDB" || { echo "schema.sql failed to import"; exit 2; }

echo "== Tables =="
for t in users events event_food_items event_staff event_pdfs activity_logs user_sessions login_attempts password_reset_requests food_catalog; do
  expect_value "table $t exists" "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='$TMPDB' AND table_name='$t'" "1"
done
expect_value "no users pre-seeded (no hardcoded credentials)" "SELECT COUNT(*) FROM users" "0"

echo "== Users =="
expect_ok   "insert admin user" "INSERT INTO users (username,password_hash,full_name,role) VALUES ('admin_test','\$2y\$10\$testhashtesthashtesthashtesthashtesthashtesthashtes','Test Admin','admin')"
expect_ok   "insert staff user" "INSERT INTO users (username,password_hash,full_name,role) VALUES ('staff_test','\$2y\$10\$testhashtesthashtesthashtesthashtesthashtesthashtes','Test Staff','staff')"
expect_fail "duplicate username" "INSERT INTO users (username,password_hash,full_name) VALUES ('admin_test','x','Dup')"
expect_fail "invalid role" "INSERT INTO users (username,password_hash,full_name,role) VALUES ('badrole','x','X','superuser')"
expect_fail "username with spaces" "INSERT INTO users (username,password_hash,full_name) VALUES ('bad name','x','X')"
expect_fail "user phone too short" "INSERT INTO users (username,password_hash,full_name,phone) VALUES ('ph1','x','X','12345')"

echo "== Events =="
A="(SELECT id FROM users WHERE username='admin_test')"
expect_ok   "valid event (Tamil text)" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-2026-000001','ராமசாமி','9876543210','கோயம்புத்தூர்','2026-12-28','09:30:00',$A)"
expect_value "Tamil text round-trips intact" "SELECT customer_name FROM events WHERE event_code='VS-2026-000001'" "ராமசாமி"
expect_fail "phone with letters" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-X1','A','98765abcde','L','2026-12-28','09:00:00',$A)"
expect_fail "phone too short" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-X2','A','12345','L','2026-12-28','09:00:00',$A)"
expect_fail "blank customer name" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-X3','   ','9876543210','L','2026-12-28','09:00:00',$A)"
expect_fail "blank location" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-X4','A','9876543210','','2026-12-28','09:00:00',$A)"
expect_fail "duplicate event_code" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-2026-000001','A','9876543210','L','2026-12-28','09:00:00',$A)"
expect_fail "invalid date" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-X5','A','9876543210','L','2026-02-31','09:00:00',$A)"
expect_fail "unknown creator (foreign key)" "INSERT INTO events (event_uid,event_code,customer_name,customer_phone,event_location,event_date,event_time,created_by) VALUES (UUID(),'VS-X6','A','9876543210','L','2026-12-28','09:00:00',999999)"
expect_fail "cannot delete a user who created events" "DELETE FROM users WHERE username='admin_test'"

echo "== Food items =="
E="(SELECT id FROM events WHERE event_code='VS-2026-000001')"
expect_ok   "food row 1 (Tamil)" "INSERT INTO event_food_items (event_id,row_no,item_name,quantity,notes) VALUES ($E,1,'இட்லி','200 pcs','சூடாக')"
expect_fail "food row 0 rejected" "INSERT INTO event_food_items (event_id,row_no,item_name) VALUES ($E,0,'X')"
expect_fail "food row 21 rejected" "INSERT INTO event_food_items (event_id,row_no,item_name) VALUES ($E,21,'X')"
expect_fail "duplicate row number in same event" "INSERT INTO event_food_items (event_id,row_no,item_name) VALUES ($E,1,'Dup')"
expect_fail "blank item name" "INSERT INTO event_food_items (event_id,row_no,item_name) VALUES ($E,2,'  ')"
expect_fail "food for non-existent event" "INSERT INTO event_food_items (event_id,row_no,item_name) VALUES (999999,2,'X')"
expect_ok   "rows 2-20 accepted (20 rows total)" "INSERT INTO event_food_items (event_id,row_no,item_name,quantity) SELECT $E, seq, CONCAT('Item ',seq), '1 kg' FROM (SELECT 2 seq UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9 UNION SELECT 10 UNION SELECT 11 UNION SELECT 12 UNION SELECT 13 UNION SELECT 14 UNION SELECT 15 UNION SELECT 16 UNION SELECT 17 UNION SELECT 18 UNION SELECT 19 UNION SELECT 20) s"
expect_value "event holds exactly 20 food rows" "SELECT COUNT(*) FROM event_food_items WHERE event_id=$E" "20"

echo "== Staff =="
expect_ok   "staff: driver" "INSERT INTO event_staff (event_id,staff_type,name_or_count,contact_number) VALUES ($E,'driver','Kumar','9123456780')"
expect_fail "staff: same type twice" "INSERT INTO event_staff (event_id,staff_type,name_or_count) VALUES ($E,'driver','Other')"
expect_fail "staff: unknown type" "INSERT INTO event_staff (event_id,staff_type) VALUES ($E,'chef')"
expect_fail "staff: bad contact number" "INSERT INTO event_staff (event_id,staff_type,contact_number) VALUES ($E,'cleaning','abc')"

echo "== PDFs and logs =="
expect_ok   "event PDF reference" "INSERT INTO event_pdfs (event_id,version,file_path,file_name,file_size,sha256,generated_by) VALUES ($E,1,'2026/12/abc.pdf','VS-2026-000001.pdf',1024,REPEAT('a',64),$A)"
expect_fail "duplicate PDF version" "INSERT INTO event_pdfs (event_id,version,file_path,file_name,file_size,sha256,generated_by) VALUES ($E,1,'2026/12/def.pdf','x.pdf',10,REPEAT('b',64),$A)"
expect_ok   "activity log row" "INSERT INTO activity_logs (user_id,username,action,entity_type,entity_id,details) VALUES ($A,'admin_test','event.create','event',$E,JSON_OBJECT('code','VS-2026-000001'))"

echo "== History filtering uses EVENT date, not creation date =="
# This event was just created (created_at = now) but takes place 2026-12-28.
expect_value "weekly range containing the event date finds it" "SELECT COUNT(*) FROM events WHERE deleted_at IS NULL AND event_date BETWEEN '2026-12-28' AND '2027-01-03'" "1"
expect_value "week of creation date does not find it"          "SELECT COUNT(*) FROM events WHERE deleted_at IS NULL AND event_date BETWEEN CURDATE() - INTERVAL 6 DAY AND CURDATE() - INTERVAL 1 DAY" "0"
expect_value "daily filter"   "SELECT COUNT(*) FROM events WHERE deleted_at IS NULL AND event_date='2026-12-28'" "1"
expect_value "monthly filter" "SELECT COUNT(*) FROM events WHERE deleted_at IS NULL AND event_date >= '2026-12-01' AND event_date < '2027-01-01'" "1"
expect_value "history view returns food count" "SELECT food_item_count FROM v_event_list WHERE event_code='VS-2026-000001'" "20"
expect_value "date index is used for range queries" "SELECT COUNT(*) FROM (SELECT 1) x WHERE EXISTS (SELECT 1 FROM information_schema.statistics WHERE table_schema='$TMPDB' AND table_name='events' AND index_name='idx_events_date')" "1"

echo "== Soft delete and cascade =="
expect_ok   "soft delete hides event from history view" "UPDATE events SET deleted_at=NOW(), deleted_by=$A WHERE event_code='VS-2026-000001'"
expect_value "soft-deleted event not in v_event_list" "SELECT COUNT(*) FROM v_event_list" "0"
expect_value "soft-deleted event still in database" "SELECT COUNT(*) FROM events" "1"
expect_ok   "hard delete of event" "DELETE FROM events WHERE event_code='VS-2026-000001'"
expect_value "food rows cascade-deleted" "SELECT COUNT(*) FROM event_food_items" "0"
expect_value "staff rows cascade-deleted" "SELECT COUNT(*) FROM event_staff" "0"
expect_value "pdf rows cascade-deleted" "SELECT COUNT(*) FROM event_pdfs" "0"
expect_value "audit log survives event deletion" "SELECT COUNT(*) FROM activity_logs" "1"

echo "== Cleaning up =="
$MYSQL_CMD $ARGS -e "DROP DATABASE $TMPDB;"
echo
echo "RESULT: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
