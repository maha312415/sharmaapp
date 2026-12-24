# Stage 9 review: fixes and test report (24 Dec 2026)

## Result
No test, build or migration was executed. PHP, MySQL/MariaDB, Flutter, Dart and an Android SDK were
not available in the review environment. **No PDF from the real app is included.**

## Fixed
1. Migration 002 checked only `veg_count`. It now checks both columns and both constraints
   separately, adds only what is missing, and skips (without failing) a constraint that stored
   values would violate.
2. The count field accepted input such as `0x10` or `+5` and converted it. Digits only now.

## Modified in this review
| File | Change |
|---|---|
| database/migrations/002_veg_non_veg_counts.sql | Rewritten as above |
| backend/tests/run.php | Partial-migration, existing-constraint, bad-value and record-preservation checks |
| flutter_app/lib/core/events/event_form.dart | Digits-only count validation |
| flutter_app/test/event_test.dart | Cases for the above |
| flutter_app/pubspec.yaml | `integration_test` (development only) |
| flutter_app/integration_test/pdf_samples_test.dart (new) | Builds three PDFs with the app's renderer |
| flutter_app/test_driver/integration_test.dart (new) | Saves them on the computer |
| .github/workflows/verify.yml (new) | Runs backend tests, Flutter tests and the PDF generation |
| docs/STAGE9_REVIEW_TEST_REPORT.md (new) | This report |

## Checked by reading the code (not run)
| Case | Expected behaviour |
|---|---|
| Veg only / Non-Veg only / both | Only ticked fields show; unticked is sent as null |
| Untick | The count is cleared and saved as null |
| Edit an old event | Retired staff rows are not deleted; only the two active types are replaced |
| Old "persons" record | Shown until Veg or Non-Veg is ticked |
| Staff | Only Serving Students and Cleaning accepted and shown |
| PDF | Right-hand columns are Name and event_date (not creation or print date); long text wraps |

## Behaviour to confirm with the client
* Old event: after ticking a category and saving, unticking both brings the old "persons" number
  back, because it is still stored. In the PDF it prints as "நபர்கள்".
* While a category is ticked, the old persons count and its contact number are not shown or printed.
* Staff counts and contacts print under each category, because Name and Date took those columns.

## How to get real results
Push the project to your private GitHub repository, open **Actions > Verify and sample PDFs >
Run workflow**, then download the artifacts:
* `backend-report-0` (MariaDB 10.11), `backend-report-1` (MySQL 8.0)
* `flutter-report-and-real-pdfs`: test log, PDFs and page images made by the app on an Android emulator

The workflow itself has never run, so its first run may need a correction. Send the failed step's log.
The sample events in the PDF test are made up and are not read from your database.
On your own computer with a phone connected, from flutter_app/:

    bash prepare_android.sh && flutter pub get
    flutter drive --driver=test_driver/integration_test.dart --target=integration_test/pdf_samples_test.dart

PDFs appear in flutter_app/build/pdf_samples/.

## Check after running migration 002
    SHOW COLUMNS FROM events LIKE '%veg_count';   -- expect 2 rows
    SELECT constraint_name FROM information_schema.table_constraints
     WHERE table_schema = DATABASE() AND table_name = 'events' AND constraint_type = 'CHECK';
    -- expect chk_events_veg and chk_events_non_veg among them
