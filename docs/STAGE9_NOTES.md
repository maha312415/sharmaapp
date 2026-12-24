# Stage 9: Veg / Non-Veg, two staff categories

Later fixes and the current test status: STAGE9_REVIEW_TEST_REPORT.md.

## Status
* **NOT TESTED BY EXECUTION.** PHP, MySQL/MariaDB, Flutter, Dart and Kotlin were not available.
* Name / Date PDF change done: the two right-hand top columns are now பெயர் and தேதி (event date).
  Staff counts and contacts moved under each category. No database change for this.
* Nothing was deployed and no live database was touched.

## Modified files
| File | Change and reason |
|---|---|
| database/migrations/002_veg_non_veg_counts.sql (new) | Adds nullable `events.veg_count`, `non_veg_count` with range checks; records schema version 2. Re-runnable; removes no data. |
| database/schema.sql | Same columns for fresh installs. The staff ENUM is unchanged so old rows survive. |
| backend/src/Validation/EventValidator.php | Accepts only `service_students` and `cleaning`; validates counts 1-100000 or null. |
| backend/src/Services/EventService.php | Saves counts. An update that omits a count keeps it; null clears it. |
| backend/src/Repositories/EventRepository.php | Returns counts and `legacy_persons`; hides retired staff types; an edit replaces only the two active types, so retired rows are no longer at risk of deletion. |
| flutter_app/lib/core/events/event_form.dart | Two staff types; Veg/Non-Veg state, validation and JSON; old persons count. |
| flutter_app/lib/features/events/event_form_screen.dart | Two checkboxes; each shows its own count field. |
| flutter_app/lib/features/events/event_detail_screen.dart | Shows selected counts and, for old records, the old persons count. |
| flutter_app/lib/features/pdf/pdf_layout.dart | Right-hand columns are Name and event Date; the category column holds count and contact; widths and six rows unchanged. |
| flutter_app/assets/pdf/...updated.pdf | Blank form shown in the app: Ladies, Management, Driver rows covered in white. The untouched original stays in assets/pdf/. |
| backend/tests/run.php | Updated for two types; new count, legacy-record and migration checks. |
| flutter_app/test/event_test.dart, pdf_layout_test.dart | Veg only, Non-Veg only, both, validation, checkbox and PDF column tests. |
| backend/tests/postman_collection.json, docs/03_BACKEND_API_DOCUMENTATION.md | New request fields and staff types. |

No change was needed in controllers, routes, history service, history list, or the Android PDF renderer.
The project has no staff total calculation, so none was changed or added.

## Old records
* The old "persons" number is not split into Veg/Non-Veg (there is no way to know the split).
  It is shown as "நபர்கள் (பழைய பதிவு)" until Veg or Non-Veg is ticked and saved. It stays in the database.
* Ladies / Management / Driver rows stay in the database but are not shown or printed.
* PDFs already saved are unchanged historical files. Regenerate to get the new layout.

## Backend testing report
Executed: none of the PHP or SQL. Only a text comparison of bracket counts in some edited files.
To run (needs a MySQL account that can create databases and users):

    cd backend
    TEST_DB_ADMIN_USER=root TEST_DB_ADMIN_PASS= php tests/run.php

Also run: `cd database && bash verify_schema.sh`.
The files under docs/test_results/ are from earlier stages and do not cover these changes.

## Flutter testing / build report
Executed: nothing (no analyze, test, format or APK build). To run:

    cd flutter_app
    bash prepare_android.sh
    flutter pub get
    dart format lib test      # the GitHub workflow fails on unformatted files
    flutter analyze
    flutter test
    flutter build apk --debug --dart-define=API_BASE_URL=<url>

## Run locally (XAMPP)
1. Keep the folder name `varma_sharma_caters_stage8` in htdocs, or pass your own API_BASE_URL.
2. Existing local database: export a backup, then import database/migrations/002_veg_non_veg_counts.sql.
   New database: follow backend/README.md (import schema.sql, create accounts and admin).
3. Copy your own backend/.env into place (it is not in this ZIP), or start from .env.example.
4. Run the app as above. A phone needs the PC's LAN IP in API_BASE_URL.

## Manual checks after building
Veg only, Non-Veg only, both: save, reopen, edit, untick. Open an old event, edit and save it.
Generate a PDF for an old and a new event and check the right-hand column. Open the blank form.

## Hostinger deployment (later, after your review)
1. Export the production database from phpMyAdmin (hPanel > Databases) and copy the current
   backend folder, including .env and storage/pdfs.
2. Try the migration on a copy of that export first.
3. In a quiet period, select the production database in phpMyAdmin and import
   database/migrations/002_veg_non_veg_counts.sql. Do NOT import schema.sql over production.
4. Upload the three changed files under backend/src/. Do not overwrite .env or storage/.
5. Build the app with your HTTPS API_BASE_URL and install it.
Order matters: database, then PHP, then app. A new app on the old PHP would silently lose the counts.
An older app on the new PHP cannot save events that use the retired staff types (422).
Rollback: restore the three old PHP files. The new columns can stay. Note that the old PHP deletes
all staff rows of any event it edits, including legacy ones.

## Open items
1. Confirm the Name/Date layout on a real device, then regenerate any saved PDF that needs it.
2. Run the tests and build above.
3. The client's printed contact number and brand spelling items in
   KNOWN_LIMITATIONS.md are unchanged.

## Name / Date testing
Previews (name_date_preview_samples.pdf): new event, existing event (data from the client screenshot),
long name. Checked by eye: Name and event date in the right-hand columns, no overlapping text, long name
wraps and pushes the last three food rows to page 2.
These are NOT output of the app. They were rendered with Chromium from a copy of the layout rules, so
line breaks, row heights and page breaks can differ on Android. The changed Dart code and its tests have
not been executed. Generate the same three cases on a phone before release.
An update to the app alone delivers this PDF change; it needs no database or PHP change of its own.
