# Deploying on Hostinger

Nothing has been deployed, and these steps have not been tried on Hostinger.
Do them after the APK and the tests in STAGE10_FINAL_REPORT.md have passed.

Needs PHP 8.1 or newer. SSH (used by the command-line tools) is listed by Hostinger for Web
Premium, Web Business and cloud plans: https://www.hostinger.com/support/?p=430

## 1. Back up
In phpMyAdmin, Export the whole database (SQL). Download the current backend folder, including
.env and storage/pdfs. Keep both off the server.

## 2. Database
* Existing database: **do not import schema.sql.** Run `SELECT * FROM schema_version;`.
  If version 2 is missing, import `database/migrations/002_veg_non_veg_counts.sql`
  before uploading the new code.
* New installation only: create a database and user in hPanel, remove the CREATE DATABASE and
  USE statements from schema.sql, then import it.

## 3. Files
Keep the code outside the web folder:

    /home/<account>/vs_app/backend/        <- the whole backend folder, with .env
    <subdomain web folder>/index.php       <- 2 lines, below
    <subdomain web folder>/.htaccess       <- copy of backend/public/.htaccess

index.php:

    <?php
    require '/home/<account>/vs_app/backend/public/index.php';

When updating, replace backend/src, backend/tools and backend/public. **Keep .env and storage/.**
If your current server layout already works and blocks .env, keep it.

## 4. .env (new installation, or check the existing one)
Start from .env.example. Required: APP_ENV=production, APP_DEBUG=false, REQUIRE_HTTPS=true,
APP_TIMEZONE=Asia/Kolkata, and the real DB_HOST, DB_NAME, DB_USER, DB_PASS.
TRUST_PROXY stays false unless you know a proxy you control is in front.

## 5. HTTPS and checks
Turn on SSL for the subdomain, then (replace the address):

    curl -i https://api.example.com/api/auth/me          # 401 UNAUTHENTICATED
    curl -i -X POST https://api.example.com/api/auth/login -H "Content-Type: application/json" \
         -d '{"username":"nobody","password":"wrong"}'   # 401 INVALID_CREDENTIALS (database works)
    curl -i https://api.example.com/.env                 # 403 or 404, never the file

A 500 means a configuration problem: read the PHP error log in hPanel.
If signed-in requests answer 401, the Authorization header is not reaching PHP: check that
.htaccess was copied.

## 6. App
Build the APK with API_BASE_URL set to the https address (INSTALL.md). Install it on all phones
right after the backend update; an older app may still offer the removed staff category.
Then follow FOUR_ADMIN_SETUP.md.

## Rollback
Restore the saved backend folder. Migration 002 only adds two empty-able columns, so the
database normally does not need restoring.
