#!/usr/bin/env bash
# Needs Flutter (stable) and the Android SDK. Same steps as the GitHub workflow.
set -euo pipefail
cd "$(dirname "$0")"
bash prepare_android.sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
# With no address given, build for the Android emulator (10.0.2.2 = this computer).
# A physical phone needs --dart-define=API_BASE_URL=<LAN or HTTPS address>.
if [ "$#" -eq 0 ]; then
  set -- --dart-define=API_BASE_URL=http://10.0.2.2/varma_sharma_caters_stage8/backend/public
fi
flutter build apk --debug "$@"
ls -l build/app/outputs/flutter-apk/app-debug.apk
