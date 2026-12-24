# Stage 11 (24 Dec 2026)
Only `varma_sharma_caters_stage10_corrected.zip` was supplied. The original Stage 10 ZIP was not,
so changes were compared with the ZIP's git HEAD (Stage 8).

## Changes
| File | Change |
|---|---|
| flutter_app/lib/features/pdf/pdf_layout.dart | Name and event date print once, in the two right-hand columns. Left column: phone, location, time, notes (6 rows to 4). |
| flutter_app/test/pdf_layout_test.dart | Updated for 4 rows; new "printed only once" test. |
| flutter_app/lib/core/api/api_config.dart | Default address is the emulator address (was localhost), matching the build script and CI. |
| docs/KNOWN_LIMITATIONS.md | Corrected the pubspec.lock statement. |
| docs/STAGE11_REPORT.md, docs/test_results/stage11_* | This report and logs. |

No PHP or SQL change. Results: test_results/stage11_checks.txt. STAGE10 reports are history.

## Database (existing live database)
1. Export a backup in phpMyAdmin.
2. `SELECT * FROM schema_version;` If 2 is missing, import database/migrations/002_veg_non_veg_counts.sql
   BEFORE uploading the new PHP. Never import schema.sql over live data.

## Staging test (test data only)
Login; 3 new Admins and 4 phones signed in together; create/edit/delete an event at 00:00, 12:00 and
18:30; Veg only, Non-Veg only, both; open an old record; generate PDFs (long name, empty notes, old
record); Share, Save, Print; open the blank form from Home.

## Hostinger
Follow DEPLOY_HOSTINGER.md, only after the APK and staging tests pass.
