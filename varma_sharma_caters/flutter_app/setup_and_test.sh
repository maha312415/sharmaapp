#!/usr/bin/env bash
# Needs Flutter (stable) and the Android SDK. Same steps as the GitHub workflow.
set -euo pipefail
cd "$(dirname "$0")"
bash prepare_android.sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug "$@"
ls -l build/app/outputs/flutter-apk/app-debug.apk
