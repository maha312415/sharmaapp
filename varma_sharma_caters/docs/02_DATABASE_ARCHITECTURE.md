# Stage 1 – Database Architecture

Files: `database/schema.sql` (the schema) and `database/verify_schema.sh` (self-test).

**Tested on:** MariaDB 10.11 and (in Stage 2) MySQL 8.0.46 – `verify_schema.sh` gives 56 passed, 0 failed on both. The SQL uses only features common to MySQL 8.0.16+ and MariaDB 10.4+.

---

## 1. Entity-relationship diagram

```mermaid
erDiagram
    users ||--o{ events : "created_by"
    users ||--o{ user_sessions : has
    users ||--o{ password_reset_requests : requests
    users ||--o{ activity_logs : performs
    users ||--o{ event_pdfs : "generated_by"
    events ||--o{ event_food_items : "has up to 20"
    events ||--o{ event_staff : "has up to 6"
    events ||--o{ event_pdfs : "has versions"
    food_catalog ||--o{ event_food_items : "suggests"

    users {
        bigint id PK
        varchar username UK
        varchar password_hash
        enum role "admin | staff"
        tinyint is_active
        tinyint must_change_password
    }
    events {
        bigint id PK
        char event_uid UK "UUID"
        varchar event_code UK "VS-2026-000042"
        varchar customer_name
        varchar customer_phone
        varchar event_location
        date event_date "history filters use this"
        time event_time
        int row_version
        bigint created_by FK
        datetime deleted_at "soft delete"
    }
    event_food_items {
        bigint id PK
        bigint event_id FK
        tinyint row_no "1 to 20"
        varchar item_name
        varchar quantity
        varchar notes
    }
    event_staff {
        bigint id PK
        bigint event_id FK
        enum staff_type
        varchar name_or_count
        varchar contact_number
    }
    event_pdfs {
        bigint id PK
        bigint event_id FK
        int version
        varchar file_path
        char sha256
        tinyint is_current
    }
    activity_logs {
        bigint id PK
        bigint user_id FK
        varchar action
        json details
    }
```

## 2. Tables

| # | Table | Purpose | Required by you? |
|---|---|---|---|
| 1 | `users` | Admin and staff accounts, bcrypt/argon2 hash only | ✅ |
| 2 | `events` | One row per event: customer, location, date, time, creator, timestamps | ✅ |
| 3 | `event_food_items` | The 20-row food table (item, quantity, notes) | ✅ |
| 4 | `event_staff` | The staff block of the PDF form (6 fixed types, name/count + contact) | ✅ |
| 5 | `event_pdfs` | Reference (path, size, SHA-256, version) to each event's generated PDF | ✅ |
| 6 | `activity_logs` | Append-only audit trail | ✅ |
| 7 | `user_sessions` | Login sessions; only a SHA-256 hash of the token is stored; logout revokes | Added – needed for secure sessions |
| 8 | `login_attempts` | Brute-force throttling | Added – needed for secure login |
| 9 | `password_reset_requests` | "Forgot Password?" workflow | Added – the Forgot Password link must do something |
| 10 | `food_catalog` | Admin-editable food list | Added – "administrator can add or edit food items" |
| 11 | `schema_version` | Migration tracking | Added – housekeeping |
| – | `v_event_list` (view) | History list with food count and current PDF id | Added – convenience |

The five extra tables exist because three of your requirements (secure sessions, working Forgot Password, admin-editable food items) cannot be met with only the six tables listed.

## 3. Key design decisions

1. **Unique event ID.** Every event gets three identifiers: a numeric `id` (internal keys), a random UUID `event_uid` (safe in URLs, cannot be guessed), and a readable `event_code` such as `VS-2026-000042` (printed on the PDF).
2. **History uses the event date.** Daily, weekly and monthly queries filter on `events.event_date`, never `created_at`. This is tested: an event created today for 28 Dec is found by the 28 Dec week and not by today's week. The composite index `(deleted_at, event_date, event_time)` serves all three history screens.
3. **Weeks are Monday–Sunday.** The API computes the Monday and Sunday from the selected date and runs a `BETWEEN` query. Month filtering uses `>= first day AND < first day of next month`, which uses the index (unlike `MONTH(event_date) = 6`).
4. **The 20 food rows.** Only filled rows are stored, with `row_no` 1–20 keeping their printed position. A `CHECK` rejects rows 0 and 21, and a unique key rejects two rows with the same number. Quantity is text (`"50 kg"`, `"2 cans"`).
5. **Staff block.** The PDF has six fixed types. They are an `ENUM`, one row per type per event: `persons` (நபர்கள்), `service_students`, `cleaning`, `ladies`, `management`, `driver`. Each has a "name or count" field and a contact number, which matches the form's column headings (*எண்ணிக்கை / பெயர்* and *தொடர்பு எண்*). Note: I previously described the first row as "guests"; the Tamil word நபர்கள் means "persons", so that is what the enum uses.
6. **Deletion is safe.** Events are soft-deleted (`deleted_at`, `deleted_by`) and only by an administrator. Users cannot be hard-deleted while they own events (`ON DELETE RESTRICT`, tested), and `activity_logs` rows survive event deletion.
7. **Edit conflicts.** `row_version` goes up on each update. If two people edit the same event, the second save is rejected with "this event changed, reload" rather than silently overwriting.
8. **PDF storage.** PDF files live on the server **outside the web root**, served only by an authenticated endpoint. The table keeps path, size, SHA-256 (tamper check) and version. Editing an event creates version 2 and keeps version 1. Daily/weekly/monthly reports are generated from live data and not stored.
9. **No credentials in the SQL.** The file creates no users. Stage 2 provides `create_admin.php`, which asks for a password at the command line.
10. **Validation in two layers.** The PHP API validates first for friendly messages; the database then enforces the same rules (phone format, non-blank names, 1–20 rows, valid dates, foreign keys) as a safety net, so a bug or a manual edit cannot insert bad data.
11. **Time zones.** `created_at` / `updated_at` are stored in UTC; the app displays IST. `event_date` and `event_time` are stored exactly as typed, with no conversion.

## 4. Roles and permissions (enforced by the API in Stage 2)

| Action | Admin | Staff |
|---|:--:|:--:|
| Log in / log out / change own password | ✅ | ✅ |
| Create event | ✅ | ✅ |
| View events, daily/weekly/monthly history, search | ✅ | ✅ |
| Edit event | ✅ | ✅ (own events only) |
| Generate / print / share event PDF and reports | ✅ | ✅ |
| View original PDF form | ✅ | ✅ |
| **Delete event** | ✅ | ❌ |
| Add / edit food catalogue | ✅ | ❌ |
| User management, password-reset requests | ✅ | ❌ |
| View activity log | ✅ | ❌ |

These are my assumptions where your spec said "if required". Tell me if staff should see only their own events, or be able to edit everyone's, and I will change the rule.

## 5. Database account for the API (do this in Stage 2 setup)

Never let the PHP API connect as `root`. Create a limited account and grant only what is needed. Run this once, with your own strong password:

```sql
CREATE USER 'vs_api'@'localhost' IDENTIFIED BY 'CHOOSE-A-LONG-RANDOM-PASSWORD';

GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.users                    TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.user_sessions            TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.login_attempts           TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.password_reset_requests  TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.food_catalog             TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.events                   TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.event_food_items         TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.event_staff              TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.event_pdfs               TO 'vs_api'@'localhost';
GRANT SELECT, INSERT                 ON varma_sharma_caters.activity_logs            TO 'vs_api'@'localhost';  -- append-only
GRANT SELECT                         ON varma_sharma_caters.v_event_list             TO 'vs_api'@'localhost';
GRANT SELECT                         ON varma_sharma_caters.schema_version           TO 'vs_api'@'localhost';
FLUSH PRIVILEGES;
```

The `activity_logs` grant has no UPDATE or DELETE, so even a hacked API cannot erase the audit trail. The API must also run with strict SQL mode (`STRICT_TRANS_TABLES`), so invalid dates and enum values are errors instead of silent changes; Stage 2's connection code sets this.

## 6. Backups

Database backups are a Stage 2 deliverable (`backend/tools/backup.sh` plus a cron line). The plan: a nightly `mysqldump --single-transaction` of the database, kept for 30 days, plus a copy of `backend/storage/pdfs/`. On shared hosting you can also enable the host's own backup. **A backup you have never restored is not a backup**, so the documentation includes a restore test.

---

## 7. How to run and test Stage 1 locally with VS Code

### A. Install a local database (one time)
1. Install **XAMPP** (https://www.apachefriends.org) – it includes MariaDB, PHP and Apache, all of which you need again for Stage 2. Choose the version with PHP 8.1 or later.
2. Open the XAMPP Control Panel and **Start** the *MySQL* module (and *Apache*; you will need it in Stage 2).
3. Install **VS Code** and the extension **"MySQL" by Weijan Chen** (or "SQLTools" + "SQLTools MySQL/MariaDB driver") to browse the database inside VS Code. This is optional; phpMyAdmin at http://localhost/phpmyadmin works too.

### B. Open the project
VS Code → *File → Open Folder…* → select `varma_sharma_caters`. Open a terminal with *Terminal → New Terminal*.

### C. Import the schema
In the VS Code terminal (Windows, XAMPP default install, root user with no password):

```powershell
& "C:\xampp\mysql\bin\mysql.exe" -u root --default-character-set=utf8mb4 < database\schema.sql
```
If PowerShell rejects `<`, use `cmd` instead:
```cmd
cmd /c ""C:\xampp\mysql\bin\mysql.exe" -u root --default-character-set=utf8mb4 < database\schema.sql"
```
**Alternative without a terminal:** open http://localhost/phpmyadmin → *Import* → choose `database/schema.sql` → *Go*.

macOS / Linux: `mysql -u root -p < database/schema.sql`

### D. Check it worked
```sql
USE varma_sharma_caters;
SHOW TABLES;                      -- expect 11 tables plus the view v_event_list
SELECT COUNT(*) FROM users;       -- expect 0 (there is deliberately no default login)
```

### E. Run the self-test (recommended)
This needs a Bash shell. On Windows use **Git Bash** (installed with Git for Windows; in VS Code choose *Terminal → New Terminal*, then the dropdown arrow → *Git Bash*):

```bash
cd database
MYSQL_BIN="/c/xampp/mysql/bin/mysql.exe" bash verify_schema.sh
```
Expected last line: `RESULT: 56 passed, 0 failed`. The script uses its own temporary database and deletes it, so your real database is untouched. If any line says FAIL, copy the output to me before continuing, because the later stages depend on this schema.

### F. Known limits of this stage
- Tested on MariaDB 10.11 only (see top of this document).
- No PHP exists yet, so nothing can log in yet; that is Stage 2.
- The 20-row and staff structures follow the PDF; if your real paper form changes, tell me before Stage 2 so the schema changes once.


---

## Stage 2 addendum – schema audit

`schema.sql` is **unchanged** in Stage 2. The audit (run against MySQL 8.0.46 and MariaDB 10.11) found nothing that needed fixing:

* All 15 foreign keys exist and behave as documented (RESTRICT for creators/PDF authors, CASCADE for event children, SET NULL for optional links) – covered by `verify_schema.sh` and the API tests.
* Unique keys (`username`, `event_uid`, `event_code`, `(event_id,row_no)`, `(event_id,staff_type)`, `(event_id,version)`, catalogue name) are enforced; the API turns duplicates into `409`.
* 20-food-row limit: `CHECK row_no BETWEEN 1 AND 20` + unique `(event_id,row_no)` in the database, plus a 20-item limit in the API (tested with 20, 21, row 0, row 21).
* Six staff categories: `ENUM` in the database; the API additionally rejects numeric ENUM indexes.
* Soft deletion and `event_date` history filtering: tested (events created *today* for another date are never returned by "today"/"this week"/"this month").
* Tamil collation: `utf8mb4_unicode_ci` keeps look-alike Tamil words distinct (e.g. கல் ≠ கல, பால் ≠ பல்) so search and the unique catalogue name behave correctly; case-insensitive for Latin.
* Known gap (by design, documented): "exactly one current PDF per event" is enforced by the API under a row lock, not by a constraint, because MySQL 8 and MariaDB differ on partial/functional unique indexes.

Folder layout fix: the Stage 1 ZIP was flat (4 files) while these documents refer to `database/…` and `docs/…`. Stage 2 uses the layout `varma_sharma_caters/{backend,database,docs,assets}`; `schema.sql` and `verify_schema.sh` live in `database/`, reports in `docs/`.
