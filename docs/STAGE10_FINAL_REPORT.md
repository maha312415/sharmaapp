# Stage 10 final corrections (24 Dec 2026)

**No APK was built. No Android-generated PDF was produced or inspected.** This environment had no
Flutter, Dart, PHP, MySQL/MariaDB, Android SDK or network access.

## Changes and reasons
| File | Change |
|---|---|
| flutter_app/assets/pdf/…Event_Form_updated.pdf | **Home's blank form changed.** Rebuilt from the client's original: Number of Packs with Veg and Non-Veg, then Serving Students and Cleaning. Staff table redrawn; rest of page unchanged. The original stays at assets/pdf/. |
| tools/make_blank_form.py (new) | Rebuilds that form; only reads the original. |
| flutter_app/prepare_android.sh | Warns on a different Flutter version; adds the release signing file. |
| flutter_app/android/signing.gradle (new) | Release signing from untracked key.properties; unsigned without it. |
| flutter_app/.flutter-version (new) | Pins 3.47.9, matching CI. |
| flutter_app/setup_and_test.sh | With no argument it built a localhost APK; now builds for the emulator (10.0.2.2). |
| .github/workflows/flutter.yml | Default path matches the project folder; artifact is named EMULATOR-ONLY when API_BASE_URL is unset. |
| .gitignore | Ignores key.properties and keystores. |
| flutter_app/README.md | Path, Flutter version, signing notes. |
| flutter_app/integration_test/pdf_samples_test.dart | Adds midnight with empty optional values, and a multipage report. |
| docs/pdf_samples/ | Old samples and previews moved to archived/; README added. |
| docs/DEPLOY_HOSTINGER.md | Points to this report. |
| docs/STAGE10_FINAL_REPORT.md (new) | This report. |
| flutter_app/android/local.properties, flutter_app/.flutter-plugins-dependencies | Removed (machine-specific). |

No app Dart, Kotlin, PHP or SQL code changed.

## Results (this session)
| Check | Result |
|---|---|
| Original PDF unchanged (SHA-256 matches ASSET_CHECKSUMS) | PASS |
| New blank form: 1 A4 page, differs only inside the staff table, viewed | PASS |
| Shell syntax; XML and YAML parse | PASS |
| Signing line appended once over two runs (stub Flutter) | PASS |
| Time display, staff types, Veg/Non-Veg, Admin code | Read only; NOT TESTED |
| dart format / flutter analyze / flutter test | NOT TESTED |
| PHP syntax, API, database and migration tests | NOT TESTED |
| Four Admins signing in together | NOT TESTED |
| flutter_secure_storage build compatibility, FileProvider at run time | NOT TESTED |
| Debug APK | NOT TESTED (not built) |
| Android PDFs on an emulator | NOT TESTED (not generated) |
| Release signing | NOT TESTED |

STAGE10_TEST_REPORT.md records an earlier session's results. They were not repeated here.

## Name and Date: needs your decision
The generated event PDF shows Name and Date in the left details column **and** in the two right-hand
columns. The Stage 9 notes establish the right-hand columns, but the screenshot is not in the
project, and nothing says to remove the left entries (the original form has them on the left).
Left unchanged. Send the marked screenshot, or say which copy to remove.

## Remaining limitations
- Possible build failure: Flutter 3.47.9 generates Android Gradle Plugin 9.1.0; flutter_secure_storage 9.2.4 targets 8.x.
- Your removed local.properties pointed to Flutter 3.50.3; use 3.47.9, or change the pin deliberately.
- A phone APK needs API_BASE_URL set to a LAN address (debug only) or HTTPS.

## To finish testing
1. Push to a private GitHub repository; set the variable API_BASE_URL.
2. Run "Flutter debug APK" and "Verify and sample PDFs".
3. Open the generated PDFs and page images.
4. On test data, create three Admins in User Management and sign all four in (FOUR_ADMIN_SETUP.md).

## Check log
```
## checksums
146ce45de891531f686dee7ff840869203ef541c7aeeb6b0fcd78a4828850182  assets/pdf/Varma_Sharma_Caterers_Event_Form_updated.pdf
aa546e10b4d58d5944ceac018585a601dc393080999fd3fecb3397baa82574ca  flutter_app/assets/pdf/Varma_Sharma_Caterers_Event_Form_updated.pdf
## pdfinfo
Pages:           1
Page size:       595.276 x 841.89 pts (A4)
## pixel diff vs original (pt)
[306.25, 104.25, 566.0, 205.5]
## bash -n
OK ./database/verify_schema.sh
OK ./backend/tools/backup.sh
OK ./backend/tools/restore_test.sh
OK ./flutter_app/setup_and_test.sh
OK ./flutter_app/prepare_android.sh
## XML / YAML parse
OK flutter_app/android/app/src/debug/AndroidManifest.xml
OK flutter_app/android/app/src/main/AndroidManifest.xml
OK flutter_app/android/app/src/main/res/xml/pdf_paths.xml
OK flutter_app/android/app/src/main/res/drawable/launch_background.xml
OK flutter_app/android/app/src/main/res/drawable-v21/launch_background.xml
OK .github/workflows/verify.yml
OK .github/workflows/flutter.yml
OK flutter_app/pubspec.yaml
OK flutter_app/pubspec.lock
## retired staff categories in lib and backend/src (matches)
0
## machine files / secrets
0
## prepare_android.sh twice, with a STUB flutter (tests the script's appends only)
WARNING: this project is pinned to Flutter 3.47.9.
WARNING: this project is pinned to Flutter 3.47.9.

dependencies {
    implementation("androidx.core:core:1.13.1")
}

apply(from = "../signing.gradle")
## tools
flutter: not found
dart: not found
php: not found
mysql: not found
mariadb: not found
adb: not found
gradle: not found
```
