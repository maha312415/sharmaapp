# Installation and API configuration

## Backend (XAMPP or PHP hosting)
Follow `backend/README.md`: import `database/schema.sql`, copy `backend/.env.example` to `.env`, create the first admin with `tools/create_admin.php`.
Database passwords stay in `.env` on the server only.

## Build the APK with GitHub Actions
No APK is included. The project has not been built yet.

1. Create a new **private**, empty repository on github.com.
2. In a terminal inside this folder (the one containing `flutter_app` and `backend`):
   ```
   git init
   git add .
   git commit -m "Varma & Sharma Caterers"
   git branch -M main
   git remote add origin https://github.com/<user>/<repo>.git
   git push -u origin main
   ```
   Use git or GitHub Desktop. Drag-and-drop upload on the website accepts at most 100 files at a time (this project has more) and can miss the hidden `.github` folder. `.env` is git-ignored; never commit it.
3. Optional before building: set `API_BASE_URL` (see below).
4. The push starts the build. To start it again: **Actions** tab > **Flutter debug APK** > **Run workflow**.
5. **Download:** open the run with the green tick, scroll to **Artifacts**, click `debug-apk`, unzip it. Inside is `app-debug.apk`. You must be signed in to GitHub.

**If it fails:** open the red run > **build** > expand the step with the red cross. The gear menu has **Download log archive**. Send the failed step's name and its log.

## Build on a computer
Install Flutter 3.47.9 and the Android SDK, then run `bash flutter_app/setup_and_test.sh` (Git Bash on Windows).
APK path: `flutter_app/build/app/outputs/flutter-apk/app-debug.apk`

## API address (`API_BASE_URL`, set at build time)
| Where the app runs | Value |
|---|---|
| Android emulator (default) | `http://10.0.2.2/varma_sharma_caters/backend/public` |
| Real phone, same Wi-Fi as the PC | `http://<PC-LAN-IP>/varma_sharma_caters/backend/public` |
| Production | `https://your-domain/...` |

Computer: `bash flutter_app/setup_and_test.sh --dart-define=API_BASE_URL=<value>`
GitHub: add a repository **variable** (not a secret) named `API_BASE_URL` (Settings > Secrets and variables > Actions > Variables), then run the workflow again. The address is fixed inside the APK at build time and anyone holding the APK can read it, so never put passwords or keys in it.
The emulator default does not work on a real phone. Use the computer's LAN IP (find it with `ipconfig`) or a deployed HTTPS backend. If the computer's IP changes, rebuild.
For a real phone, allow Apache through the PC firewall. Plain HTTP works in debug builds only.

## Install on a phone
Copy the APK to the phone, open it and allow installs from that source.
Each GitHub build is signed with a new temporary debug key, so uninstall the old app before installing a newer APK.

## Release APK (not configured)
Needs your own signing key, an HTTPS server and `APP_ENV=production`, `REQUIRE_HTTPS=true`.
See https://docs.flutter.dev/deployment/android for signing. Do not commit the key.
