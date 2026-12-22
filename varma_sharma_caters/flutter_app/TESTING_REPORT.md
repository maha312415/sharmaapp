# Testing report - Stage 3 Part 3 (22 Dec 2026)
| Check | Result |
|---|---|
| `dart analyze` with flutter_lints on lib/, test/, tool/ (Flutter 3.47.9 sources) | No issues |
| `tool/live_events.dart` against Stage 2 PHP + MariaDB | 11/11 PASS: create, read back 20 food rows + 6 staff in Tamil, edit, retries, version conflict, server field errors, permissions, cancel |
| `tool/live_check.dart` (Part 2 regression) | 11/11 PASS |
| `flutter analyze` command | NOT RUN - no Flutter tool here |
| `flutter test` (includes new test/event_test.dart) | Written and analyzed, NOT RUN |
| Screens on a device or emulator, APK | NOT DONE |

The live checks exercise the form model and API code, not the on-screen widgets.

## Rules chosen (change if wrong)
- A food item needs a quantity containing a number (stricter than the server).
- A staff contact number needs a count or name.
- "Cancel event" is the server's soft delete, administrators only; there is no cancelled status.

## Open items
- History and PDF screens are placeholders; only the dashboard's upcoming/recent events can be opened.
- The food catalogue starts empty and cannot be edited in the app; items can be typed.
- Unsaved form text is lost if the session expires or Android closes the app.
- Screenshots not supplied; user management is read-only; release signing and HTTPS needed.
