# Flutter app (Stage 3, Part 1)
Build (needs Flutter stable + Android SDK; on Windows use Git Bash):

    ./setup_and_test.sh --dart-define=API_BASE_URL=http://<PC-LAN-IP>/varma_sharma_caters_stage8/backend/public

Omit the option for the Android emulator (uses 10.0.2.2). HTTP works in debug builds only; release needs HTTPS.
Or push this project folder to GitHub: the "Flutter debug APK" workflow builds the APK.

Live backend check (TEST database only; it changes the staff password):

    dart run tool/live_check.dart <baseUrl> <admin> <password> <staff> <password>

    dart run tool/live_events.dart <same arguments>   # creates test events

Flutter version: **3.47.9** (see `.flutter-version`; CI uses the same).
`flutter run` without API_BASE_URL uses http://localhost/..., which works on the PC only.
Release signing: see `android/signing.gradle`.
