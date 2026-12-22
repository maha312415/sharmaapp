# Testing report (Stage 8, 22-12-2026)

| Area | Status | Evidence |
|---|---|---|
| Backend | **VERIFIED** (Stage 7 run; backend unchanged since) | `php backend/tests/run.php` 294 passed, 0 failed; schema 56/0; `php -l` clean |
| App API code against that backend | **VERIFIED** (Stage 7 run) | `tool/live_events.dart`, `tool/live_check.dart`: 22 passed, 0 failed |
| Dart analysis and format | **VERIFIED with a substitute** (Stage 8 run) | Dart 3.14.4 analyze `--fatal-infos`: no issues; format: 0 changed. `flutter analyze` itself NOT RUN |
| Flutter tests | **NOT VERIFIED** | Never executed |
| Android APK build | **NOT VERIFIED** | Never executed; no APK |
| GitHub Actions run | **NOT RUN** | No repository access; no run URL |
| Real device | **NOT VERIFIED** | No APK |

## Stage 8 checks
| Check | Result |
|---|---|
| `actionlint` 1.7.7 on the workflow | exit 0 (syntax and expressions only) |
| `bash -n` on both scripts | passed |
| `prepare_android.sh` twice on a fresh clone, with a stand-in `flutter` that overwrites custom Android files | exit 0; files restored; dependency added once. Not real Flutter |
| Flutter tag 3.47.9 exists | yes (newer stable releases exist; kept because the code was analysed against it) |
| All project files survive `git add` | 134 of 134 (Stage 7 copy) |
| Network from the build machine | storage.googleapis.com, pub.dev, dl.google.com unreachable |

## Stage 8 changes
- Workflow split into visible steps, with Android SDK licences/packages, `flutter doctor -v`, APK check, and newer action versions (the old ones use Node 20).
- New `flutter_app/prepare_android.sh`, shared by CI and `setup_and_test.sh`.
- `test/dashboard_test.dart`: the fake server now returns `total_pages`, as the real API does. Without it the history screen would throw during the "menu and navigation" tests. Found by reading; the test has not been run.
- No app, UI or backend code changed.

## Stage 7 history
### Errors found and fixed
1. Backend test: 289 passed, 1 failed. It compared the client PDF with a file at a path on an earlier build machine. It now compares with the app's copy.
2. 6 Dart files failed the format check.
3. Analyzer: unused import in history_screen.dart.
4. Reset requests could not be rejected in the app; no confirmation before completing.
5. A taken username showed a generic server error.
6. A report could ignore search text that had not been submitted.
7. PDF build and rendering ran on the UI thread; out-of-memory was not caught; overwriting a longer file did not truncate.
8. A PDF table heading could be left alone at the foot of a page.
9. A phone number was hardcoded in the generated PDF footer (removed).
10. CI used `--no-fatal-infos` and ran the script without `bash`.
Added 4 backend checks: year boundary, month boundary, 105 events over two pages, long Tamil note.

## Manual checklist
Pass/Fail needs a real phone. "Server" = the API behaviour passed above; the screen is still Not Tested.

| Item | Status |
|---|---|
| Login, wrong password, forgot password, logout, session expiry | Not Tested (server) |
| Create/edit event, 20 food rows, six staff categories, conflict, cancel | Not Tested (server) |
| Daily/weekly/monthly history, search, sort, pages | Not Tested (server) |
| Original PDF: view, zoom, download, cancel download, share, print | Not Tested |
| Event PDF: generate, Tamil vowel signs, long notes, several pages | Not Tested |
| Saved PDF versions; regenerate warning; upload failure message | Not Tested |
| Reports with/without search, over 100 events | Not Tested |
| Users: add, edit, role, status, password reset, complete/reject request | Not Tested (server) |
| Food: add, edit, duplicate, activate/deactivate; staff read-only | Not Tested (server) |
| Small screen, large font, keyboard open, dialogs, landscape | Not Tested |
| Real phone over Wi-Fi | Not Tested |
