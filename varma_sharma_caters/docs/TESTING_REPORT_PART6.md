# Stage 3 Part 6: testing report (22-12-2026)

## Commands
| Command | Result |
|---|---|
| flutter pub get | NOT RUN |
| flutter analyze | NOT RUN |
| flutter test | NOT RUN |
| flutter build apk --debug | NOT RUN |

Flutter and the Android SDK were not available. No screen, API call, PDF or device size was tested.
**The project is not complete.**

## Checked by reading code (not by running)
- Splash, welcome, login, forgot password, dashboard, profile, logout and event screens are present and routed. Behaviour unverified.
- App routes used match `backend/src/App.php`. PDF upload is multipart, which the upload handler reads.
- Admin-only routes are enforced by the server.
- Tamil: a pattern search for English labels found only the word "PDF". Not a complete audit.
- Token uses secure storage; 401 signs out; no database credentials found in app or Android folders.
- Cleartext HTTP is enabled in the debug manifest only; release builds refuse non-HTTPS addresses.

## Fixed in this part
- PDF upload/download errors now show the server's reason in Tamil, including "no saved PDF".
- History filters now scroll on short screens or with the keyboard open.

## To test on a phone
Every item in Part 6 section 1, on a small and a large screen, with the keyboard open and large system font.

## Files changed in Part 6
- flutter_app/lib/core/api/auth_service.dart
- flutter_app/lib/core/api/api_exception.dart
- flutter_app/lib/features/history/history_screen.dart
- docs/INSTALL.md, docs/KNOWN_LIMITATIONS.md, docs/TESTING_REPORT_PART6.md (new)
