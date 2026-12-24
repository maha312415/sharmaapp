# Test report (24 Dec 2026)

| Check | Result |
|---|---|
| Backend suite, uploaded code, MariaDB 10.11.14 / PHP 8.3.6 | 404 passed, 1 failed (.env.example) |
| Backend suite, final code, MariaDB 10.11.14 / PHP 8.3.6 | **432 passed, 0 failed** |
| Backend suite, final code, MySQL 8.0.46 / PHP 8.3.6 | **432 passed, 0 failed** |
| Schema constraint check, MariaDB 10.11.14 | **56 passed, 0 failed** |
| Schema constraint check, MySQL 8.0.46 | **56 passed, 0 failed** |
| Pure-logic tests from the Flutter test files (Dart VM) | **15 passed, 0 failed** |
| `dart analyze` (lib, test, integration_test, test_driver), Dart 3.14.5 | No issues |
| `dart format` check, same folders | 48 files, 0 changed |
| Official `flutter format` / `flutter analyze` / `flutter test` | **NOT RUN** |
| Widget tests (including login, Admin role, time picker, event editing) | **NOT RUN** |
| Android APK | **NOT BUILT** |
| PDFs made by the Android app, checked on an emulator | **NOT GENERATED** |
| Real phone, Hostinger, your live data | **NOT TESTED** |

## Why the Android items were not run
The test machine could not download the Flutter engine, the Android SDK or pub.dev packages.
Analysis used the Flutter 3.47.9 framework and package sources from GitHub; many are not the
exact versions in pubspec.lock. The 15 logic tests are the plain `test()` blocks of
event_test, pdf_layout_test and history_test, run with a small stand-in for test/expect.
The new widget tests are analyzed only, so a first run may find mistakes in them.

## To run the rest (GitHub Actions, private repository)
1. Set the repository variable API_BASE_URL (INSTALL.md).
2. **Flutter debug APK**: format, analyze, all tests, APK (artifact `debug-apk`).
3. **Verify and sample PDFs**: backend on MariaDB and MySQL, Flutter tests, and PDFs made by
   the app on an emulator (Veg only, Non-Veg only, both, old record, long name).
   Open the PDFs and page images in the artifact and check them by eye.
These workflows have never run. Possible build risk: see KNOWN_LIMITATIONS.md (Gradle plugin
version against flutter_secure_storage 9.2.4).

## Admin checks (API level, on test data)
Passed on both databases: four logins at the same moment; separate sessions and salted hashes;
forced change of temporary passwords; create/view/edit/delete events, food items, users, history,
PDF upload/download for every Admin; existing Admin row identical after three or more accounts
were added and used; one password change or reset leaves the others working.
PDF tests here use a small stand-in file, not an app-generated PDF.

## Logs
test_results/final_backend_mariadb.txt, final_backend_mysql8.txt, final_schema_*.txt,
final_dart_logic.txt
