# Stage 0 – APK Inspection and Asset Recovery Report

Source analysed: `base.apk` (59.5 MB, Flutter release build, package `com.example.varma_sharma_caters`).

**What this is and is not.** The APK is a compiled release build. The Dart source cannot be recovered from it, so this project is a **recreation**, not an edit of the original code. What *can* be recovered exactly is the bundled assets (logo, icon, fonts), the list of packages and screens the original used, and the visible text. Everything below was read from the APK or measured from your three screenshots.

---

## 1. Recovered assets (copied byte-for-byte)

| Asset | Original location in APK | Recovered to | Details |
|---|---|---|---|
| Logo | `assets/images/logo.png` | `assets/images/logo.png` | 1542 × 1020 px, RGBA (transparent background) |
| App icon | `assets/images/app_icon.png` | `assets/images/app_icon.png` | 1024 × 1024 px |
| Tamil UI font | `assets/fonts/NotoSansTamil-Regular.ttf` | `assets/fonts/NotoSansTamil-Regular.ttf` | Noto Sans Tamil, **variable font** (weight 100–900), 72 Tamil code points, includes Latin |
| Tamil PDF font | `packages/tamil_pdf_shaper/.../Anand_MuktaMalar.ttf` | `assets/fonts/Anand_MuktaMalar.ttf` | Mukta Malar, static Regular, 72 Tamil code points, includes Latin |
| Original event form | (your upload) | `assets/pdf/Varma_Sharma_Caterers_Event_Form_updated.pdf` | A4, 1 page. Verified identical (`cmp`) to the upload; **never modified** |

SHA-256 checksums are in `docs/ASSET_CHECKSUMS.sha256`.

> **Stage 2 correction.** The Stage 1 ZIP did not actually contain these files (only the schema, two reports and the verify script). In Stage 2 they were re-extracted from `base.apk` into `assets/`, the PDF was compared byte-for-byte (`cmp`) with the upload, and the checksum file was generated. Verify any time with `cd varma_sharma_caters && sha256sum -c docs/ASSET_CHECKSUMS.sha256`.

Both fonts are SIL Open Font License fonts, so bundling them in an app is allowed.

**Observation about the logo:** the circular text reads "VARMIA & SHARMA". I have left the logo exactly as it is, since you asked me not to change the branding. If "VARMIA" is a typo in the original artwork, tell me and you can decide whether to fix it.

---

## 2. What the original app contained

Dart files visible in the compiled app:

| Original file | Meaning |
|---|---|
| `main.dart`, `splash_screen.dart`, `login_screen.dart` | Splash → Welcome → Login (your three screenshots) |
| `admin_auth_service.dart`, `user_service.dart` | Authentication and user API calls (uses `http`, `flutter_secure_storage`) |
| `users_screen.dart` | User list: "All Users", "Add User", "Active", "Account Role", "Account Status", "Member Since" |
| `profile_screen.dart` | Profile with "Account Information", "Change Password" (text in the app admits the password change was **not connected to an API**) |
| `product_selection_screen.dart`, `product_selection_history_screen.dart`, `items_data.dart`, `item_model.dart` | A **built-in catalogue of ingredients/food items** and a screen to select them |
| `pdf_service.dart`, `pdf_history_storage.dart` | PDF generation, and a **local-only** history of generated PDFs |
| `app_header.dart`, `app_sidebar.dart`, `logout_helper.dart` | Header, side navigation, logout confirmation ("Are you sure you want to logout from your account?") |

Packages the original used (and this rebuild keeps): `http`, `flutter_secure_storage`, `pdf`, `printing`, `tamil_pdf_shaper`, `share_plus`, `open_filex`, `path_provider`, `uuid`, `crypto`.

**Important finding – Tamil in PDFs.** The original used the `tamil_pdf_shaper` package with the Mukta Malar font. This is deliberate: Flutter's `pdf` package does not shape Tamil conjuncts correctly on its own, so plain Tamil text in a PDF comes out wrong. Stage 4 reuses this proven approach instead of inventing a new one.

### How the original features map to the new project

| Original feature | In the rebuild |
|---|---|
| Splash, Welcome, Login screens | Recreated pixel-for-pixel from screenshots (Stage 3) |
| User list / add user / roles / active status | Kept → **User Management** (admin only), now backed by the `users` table |
| Profile + Change Password | Kept; Change Password is now connected to a real API |
| Ingredient catalogue (`items_data.dart`) | Kept as the admin-editable `food_catalog` table, used as suggestions in the 20-row food table |
| PDF history (local only) | Replaced by the cloud-backed `event_pdfs` table; the original local-only storage is the thing your requirements say not to rely on |
| Sidebar + logout | Kept (dashboard + drawer) |

**Catalogue recovery limitation.** The ingredient list is compiled into the app's machine code (`libapp.so`). I found real entries there (for example *Aashirvaad Wheat Flour, Aavin Milk, Arokya Milk, Black Tamarind, Country Sugar (Raw Sugar), Everest Garam Masala, Paneer Momos*), but they sit among thousands of unrelated strings, and I cannot reliably tell which strings belong to the catalogue and which do not. **I have not shipped a partial or guessed list.** `food_catalog` therefore starts empty. If you have the list in any form (an old Excel file, a screenshot of the product selection screen, or an export), send it and I will build an import script. Otherwise the administrator can add items in the app.

---

## 3. Brand design tokens (measured from your screenshots)

Sampled from pixels, so accurate to within a few RGB values. Stage 3 compares the rebuild side-by-side with your screenshots.

| Token | Value | Where it is used |
|---|---|---|
| Background (cream) | `#FFF8E8` | All screens |
| Primary red | `#B6121B` | "GET STARTED" button, "Welcome!" title, "Login" heading, "Forgot Password?", progress bar |
| Gold accent | `#C9A439` / `#D0A644` | Input icons (person, lock), splash diamond |
| Light gold | `#CBB06B` | Splash divider lines |
| Pale gold border | `#F5E8C8` | Login card border, input borders |
| Progress track | `#F1E3BC` | Splash progress bar background |
| Dark brown text | `#35241C` | "Welcome Back!", body text |
| Disabled button | `#E4D8CA` | LOGIN button while fields are empty |
| Card | `#FFFFFF` | Login card (rounded ~28 px, soft shadow) |

**Typography.** Latin text in the screenshots is Roboto (Flutter's Android default), bold for titles, letter-spaced capitals for "GET STARTED", "LOGIN" and "PREPARING YOUR EXPERIENCE". Tamil text uses the bundled `NotoTamil` family (the family name the original registered in its `FontManifest`).

---

## 4. Original permissions

`INTERNET`, `READ_EXTERNAL_STORAGE`, `READ_MEDIA_*`, plus file providers for printing, sharing and opening files. The rebuild needs only `INTERNET` plus the print/share providers.

**Installation note.** The rebuild keeps the original application ID (`com.example.varma_sharma_caters`). Android will refuse to install it *over* the original app, because I do not have the original signing key. **Uninstall the old app first.** The old app's local data is lost on uninstall, which is fine because the new app stores everything in the cloud database. For a Play Store release you would change the ID from `com.example` to your own domain.
