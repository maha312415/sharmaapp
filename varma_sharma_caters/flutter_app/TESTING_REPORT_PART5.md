# Stage 3 Part 5: test report (22-12-2026)

## Checked here
- Original form PDF: asset unchanged (SHA-256 146ce45de891531f...).
- Sample PDFs: Noto Sans Tamil embedded; page 1 of the event sample looked correct.
  The samples were made with LibreOffice as layout previews. They are NOT output of the app.

## Not run (no Flutter, Android SDK or PHP here)
flutter analyze, flutter test, APK build, and the Kotlin code (never compiled).

## Pending checks on an Android phone
- Original form: view, zoom, download, share, print.
- Event PDF: Tamil vowel signs, logo, 20 rows, long notes, select text.
- "சேமித்த PDF" opens the uploaded version.
- Daily, weekly, monthly reports; more than one page; heading repeats.
- Print preview at A4; nothing clipped.

## Limits
- Android only.
- Generating an event PDF needs the server: each press uploads a new version.
- A saved PDF is not updated when the event is edited; generate again.
- Reports include the whole period and ignore the search box; they are not stored on the server.
- A single table row taller than one page would be clipped.
