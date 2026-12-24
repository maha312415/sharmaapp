#!/usr/bin/env bash
# Adds the Gradle files the project does not ship with. Used by CI and setup_and_test.sh.
set -euo pipefail
cd "$(dirname "$0")"
# `flutter create` only adds missing files. Custom Android files are saved first
# and restored afterwards in case a Flutter version replaces one.
keep="$(mktemp -d)"
cp -R android/app/src "$keep/src"
want="$(cat .flutter-version)"
flutter --version | grep -q "Flutter $want " ||
  echo "WARNING: this project is pinned to Flutter $want." >&2
flutter create --platforms=android --org com.example --project-name varma_sharma_caters .
cp -R "$keep/src/." android/app/src/
rm -rf "$keep"
# FileProvider (PDF sharing) comes from androidx.core.
grep -q 'androidx.core:core' android/app/build.gradle.kts ||
  printf '\ndependencies {\n    implementation("androidx.core:core:1.13.1")\n}\n' >> android/app/build.gradle.kts
# Release signing lives in signing.gradle and reads the untracked key.properties.
grep -q 'signing.gradle' android/app/build.gradle.kts ||
  printf '\napply(from = "../signing.gradle")\n' >> android/app/build.gradle.kts
