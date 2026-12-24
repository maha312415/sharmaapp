# Stage 10 changes

## Database
**No new migration.** Stage 10 adds no tables or columns.
The Stage 9 file `database/migrations/002_veg_non_veg_counts.sql` is required if the live database
does not have it yet. Back up first. Never import schema.sql over production.

## Modified files (compared with the uploaded Stage 9 ZIP)
| File (under flutter_app/ unless noted) | Change |
|---|---|
| lib/core/events/event_form.dart | `time12()` added; `tamilDate()` moved here |
| lib/features/events/form_widgets.dart | Re-exports the two functions |
| lib/features/events/event_form_screen.dart | 12-hour display; picker always AM/PM |
| lib/features/events/event_detail_screen.dart | 12-hour time; shows who created and last edited |
| lib/features/history/history_screen.dart | 12-hour time |
| lib/features/dashboard/dashboard_screen.dart | 12-hour time |
| lib/features/pdf/pdf_layout.dart | 12-hour time in event PDF and report; one "Number of Packs" cell; column widths adjusted |
| test/event_test.dart, test/pdf_layout_test.dart | New cases |
| integration_test/pdf_samples_test.dart | Sample times and a Non-Veg-only case |
| backend/tests/run.php (project root) | Four-Admin and concurrency tests |
| docs/ (project root) | This file, FOUR_ADMIN_SETUP.md, STAGE10_TEST_REPORT.md, logs, previews |

No backend application code changed.

## Already in place before Stage 10
Multiple Admins, hashed passwords, separate sessions, stale-edit protection, created_by/updated_by,
and removal of Ladies (Stage 9). If a phone still shows Ladies, it is probably running an older
build, or showing an older saved PDF version. Saved PDFs are not rewritten; regenerate them.

## Stored time
Unchanged: 24-hour in the database and API. Only what is displayed differs.

## Possibly to confirm with the client
* The blank printed form in the app still has a "நபர்கள்" row, not separate Veg / Non-Veg rows.
* Old records without a Veg/Non-Veg split still print their old "நபர்கள்" number.

## Deployment order (after your review; nothing was deployed)
1. Back up the production database and backend folder.
2. If Stage 9 is not live: apply migration 002, then upload backend/src (keep .env and storage/).
3. Install the new APK. Then create the accounts.
