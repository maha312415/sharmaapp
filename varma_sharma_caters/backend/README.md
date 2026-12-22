# Varma & Sharma Caters – Backend API (Stage 2)

PHP 8.1+ · MySQL 8 / MariaDB 10.4+ · PDO prepared statements · JSON REST API · no Composer packages needed.

```
varma_sharma_caters/
  assets/      logo, icon, fonts, original client PDF (recovered from base.apk; never modified)
  backend/     this API  (only backend/public is web-facing)
  database/    schema.sql, verify_schema.sh
  docs/        reports, database architecture, API documentation, asset checksums
```

## 1. Install XAMPP (Windows)

1. Install XAMPP with **PHP 8.1 or newer** from <https://www.apachefriends.org>.
2. XAMPP Control Panel → **Start Apache** and **Start MySQL** (it is MariaDB; supported).
3. Check PHP: open a terminal in the project and run `C:\xampp\php\php.exe -v`.
   Make sure `extension=pdo_mysql`, `mbstring` and `fileinfo` are enabled in `C:\xampp\php\php.ini` (they are by default).

Put the project in `C:\xampp\htdocs\varma_sharma_caters`. The API is then at
`http://localhost/varma_sharma_caters/backend/public/api/...`.
The `.htaccess` files in the project **deny web access to everything except `backend/public`**
(`.env`, source code, PDFs and the schema all return 403). This was tested on Apache 2.4.
For production, point the web server's document root at `backend/public` and keep the project outside it.

## 2. Create the database

PowerShell (XAMPP root account has no password by default):
```powershell
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root --default-character-set=utf8mb4 < database\schema.sql"
```
macOS/Linux: `mysql -u root -p --default-character-set=utf8mb4 < database/schema.sql`

Or phpMyAdmin → Import → `database/schema.sql`. Optional self-test (own temporary database, then deleted):
`cd database && MYSQL_BIN="/c/xampp/mysql/bin/mysql.exe" bash verify_schema.sh` → expect `56 passed, 0 failed`.

## 3. Create the limited database accounts (never let the API use `root`)

Run in phpMyAdmin → SQL, or the `mysql` client. **Choose your own long random passwords.**

```sql
CREATE USER 'vs_api'@'localhost' IDENTIFIED BY 'CHOOSE-A-LONG-RANDOM-PASSWORD';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.users                   TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.user_sessions           TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.login_attempts          TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.password_reset_requests TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.food_catalog            TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.events                  TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.event_food_items        TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.event_staff             TO 'vs_api'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON varma_sharma_caters.event_pdfs              TO 'vs_api'@'localhost';
GRANT SELECT, INSERT                 ON varma_sharma_caters.activity_logs           TO 'vs_api'@'localhost'; -- append-only
GRANT SELECT                         ON varma_sharma_caters.v_event_list            TO 'vs_api'@'localhost';
GRANT SELECT                         ON varma_sharma_caters.schema_version          TO 'vs_api'@'localhost';

-- read-only account used only by tools/backup.sh
CREATE USER 'vs_backup'@'localhost' IDENTIFIED BY 'ANOTHER-LONG-RANDOM-PASSWORD';
GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES ON varma_sharma_caters.* TO 'vs_backup'@'localhost';
FLUSH PRIVILEGES;
```

## 4. Configure

```bash
cd backend
cp .env.example .env        # Windows: copy .env.example .env
```
Edit `.env` (never commit it; `.gitignore` already excludes it). For XAMPP on your own PC:
`APP_ENV=local`, `REQUIRE_HTTPS=false`, `DB_HOST=127.0.0.1`, `DB_USER=vs_api`, `DB_PASS=<your password>`.
If a value contains ` #`, wrap it in quotes. All other settings are explained in `.env.example`.
The Flutter app only ever receives the API URL – never database credentials.

## 5. Create the first administrator

No user exists after import (by design – no default password).
```powershell
C:\xampp\php\php.exe tools\create_admin.php --username=owner --full-name="Shop Owner"
```
You are asked for the password (min. 8 characters, letters + a digit; text may be visible on Windows).
Forgot the only admin password? Run `php tools/reset_admin_password.php --username=owner` on the server.
Other users are then created by the admin in the app (API: `POST /api/users`); they must change the
admin-issued password at first sign-in.

## 6. Try it with Postman

1. Import `tests/postman_collection.json`.
2. Collection → **Variables**: set `base_url` (default `http://localhost/varma_sharma_caters/backend/public`), `username`, `password`.
3. Run *1 Auth → Login*; its script stores the token automatically (all other requests use it as a Bearer token).
4. Run *Create event* (stores `event_id` and `row_version`), then *Get*, *Update* (stores the new `row_version`), *History*, *Upload PDF* (pick a file in the `pdf` form field).
5. A quick check without Postman: `curl http://localhost/varma_sharma_caters/backend/public/api/auth/me` must answer `401 UNAUTHENTICATED` – it proves Apache, PHP, the rewrite rules and the database config are all working (a database problem would give 500).

Without Apache: `php -S 127.0.0.1:8000 -t public public/index.php` (from `backend/`) → `http://127.0.0.1:8000/api/...`.

## 7. Automated tests

```bash
cd backend
TEST_DB_ADMIN_USER=root TEST_DB_ADMIN_PASS= php tests/run.php
```
Needs a MySQL account that can `CREATE DATABASE` / `CREATE USER`. The runner builds a throw-away database from
`database/schema.sql`, creates the limited account above, starts the real API on a random port, runs ~290 HTTP
checks and drops everything. To test through your own Apache:
`TEST_BASE_URL=http://localhost/varma_sharma_caters/backend/public TEST_ENV_PATH=<file Apache reads via SetEnv VS_ENV_FILE> php tests/run.php`.

## 8. Deploying on HTTPS hosting

1. Upload the project **above** the web root; make `backend/public` the document root (or a subfolder alias). On cPanel hosts with only `public_html`, put the project in the home folder and symlink/point a subdomain to `backend/public`.
2. Install a TLS certificate (Let's Encrypt/AutoSSL) and force HTTPS. In `.env`: `APP_ENV=production`, `APP_DEBUG=false`, `REQUIRE_HTTPS=true` – the API then refuses plain HTTP and sends HSTS.
3. Behind a reverse proxy or load balancer that you control: `TRUST_PROXY=true` (so client IPs for rate limiting and HTTPS detection are correct). Never enable it when clients can reach PHP directly – they could forge the header.
4. Create the database/accounts (steps 2–3, with a *different* password from your PC), import `schema.sql` (on shared hosting delete the `CREATE DATABASE`/`USE` lines first and import into the database made in cPanel), create the admin (step 5).
5. Set `STORAGE_PATH` to a folder outside the web root that PHP can write (`chmod 750`, owner = the PHP user). The API refuses to start storing PDFs inside `public/`.
6. PHP limits: `upload_max_filesize`/`post_max_size` ≥ `PDF_MAX_BYTES` (default 5 MB). `public/.htaccess` sets 6M/7M for mod_php; on PHP-FPM set them in `.user.ini`/pool config. Larger uploads return `413 FILE_TOO_LARGE`.
7. Nginx has no `.htaccess`: route everything to `public/index.php` (`try_files $uri /index.php?$query_string;`), pass the `Authorization` header (`fastcgi_param HTTP_AUTHORIZATION $http_authorization;`), and `deny all` for dot-files.
8. Backups – cron: `30 2 * * * /path/backend/tools/backup.sh` (dump + PDFs, 30 days kept; set `BACKUP_DB_USER/PASS`, `BACKUP_DIR` in `.env`). **Run `tools/restore_test.sh` after the first backup and monthly** – it restores into a temporary database and re-checks every PDF's SHA-256.
9. Keep PHP, the OS and MySQL patched. Rotate the DB password if it was ever exposed.

## 9. Security summary

| Area | What is implemented |
|---|---|
| Passwords | `password_hash` (bcrypt), 8–72 chars, letter + digit; rehashed automatically when the algorithm improves |
| Sessions | 256-bit random token; only its SHA-256 is stored; absolute (7 d) and idle (72 h) expiry; logout, password change, deactivation and admin reset revoke sessions |
| Brute force | failures counted per username+IP (5), per IP (30), per username (20) in 15 min → `429`; the attempt is recorded *before* the password check, so parallel guesses cannot bypass it; forgot-password limited per IP |
| Enumeration | same error for unknown user / wrong password; forgot-password always answers 202 |
| Authorization | role checked on every request from the database (role changes apply instantly); staff may edit only their own events; admin-only routes return 403 |
| SQL | PDO native prepared statements everywhere; the only interpolated values are validated integers or fixed column lists |
| Input | strict type/length/format validation, control characters stripped, 422 with per-field messages |
| Output | JSON only, `<>&` escaped (`\u003C`), `nosniff`, `no-store`, `X-Frame-Options` |
| Files | PDF magic bytes + end marker + MIME sniff, size limit, random server-side names, stored outside `public/`, SHA-256 verified on every download, path-traversal guard |
| Database | limited account; `activity_logs` append-only; strict SQL mode; UTC timestamps |
| Secrets | `.env` only, git-ignored, denied by `.htaccess`; no credentials in the app |

## 10. Known limitations (honest list)

* Rate limiting covers login and forgot-password. Other endpoints are protected by authentication only; add a web-server/WAF limit (e.g. Cloudflare, `mod_evasive`, nginx `limit_req`) if the API is exposed to the open internet.
* Staff may upload a PDF for any event (the Stage 1 permission table lets all staff generate PDFs). Tell me if that should be limited to their own events.
* `event_code` uses the database ID (`VS-2026-000042`); failed inserts can leave gaps in the numbers, and numbering does not restart each year.
* Only one current PDF per event is guaranteed by the API (row lock), not by a database constraint.
* Tests ran on PHP 8.3 only; PHP 8.1 compatibility was checked by syntax lint, not by execution.
