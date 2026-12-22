# Stage 3 Part 4: test report (22-12-2026)

**No tests were run.** Flutter, Dart and PHP were not available, so `flutter analyze`,
`flutter test` and `php backend/tests/run.php` are all NOT RUN.

Written but not run: `test/history_test.dart` (Monday-Sunday, year boundary, query
parameters). `test/dashboard_test.dart` was updated for the new history screen.

Checked by reading the code only: the backend filters on `event_date`; the app reads
only `/api/history/{daily,weekly,monthly}`.

## To run
    cd flutter_app && flutter pub get && flutter analyze && flutter test
    php backend/tests/run.php

## Manual checks (all pending)
- Daily: pick a date; count and list match MySQL.
- Weekly: Monday and Sunday included, next Monday excluded.
- Monthly: change month and year.
- Search by name and by phone; clear; both sort orders.
- More than 20 events: next and previous page.
- Open an event: customer, event, staff, food, quantity, notes.
