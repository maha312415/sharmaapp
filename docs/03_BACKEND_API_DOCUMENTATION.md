# Stage 2 – Backend API Documentation

Base URL (XAMPP): `http://localhost/varma_sharma_caters/backend/public` · Production: `https://your-domain/…`
All requests/responses are JSON (`Content-Type: application/json`) except PDF upload (multipart) and PDF download.

## Conventions

**Authentication.** `POST /api/auth/login` returns a token. Send it on every other call: `Authorization: Bearer <token>`.

**Success:** `{ "success": true, "data": … }`  **Error:** `{ "success": false, "error": { "code": "…", "message": "…", "fields": { "field": "message" } } }`

| HTTP | `error.code` | Meaning |
|---|---|---|
| 400 | `INVALID_JSON` | body is not a JSON object |
| 401 | `UNAUTHENTICATED` / `INVALID_CREDENTIALS` | missing, expired or revoked token / wrong login |
| 403 | `FORBIDDEN` | role not allowed (staff on an admin route, staff editing another's event) |
| 403 | `ACCOUNT_INACTIVE` | correct password but account deactivated |
| 403 | `PASSWORD_CHANGE_REQUIRED` | admin-issued temporary password must be changed first (only `/auth/me`, `/auth/change-password`, `/auth/logout` work) |
| 403 | `HTTPS_REQUIRED` | `REQUIRE_HTTPS=true` and the request used HTTP |
| 404 | `NOT_FOUND` | unknown endpoint, or missing/soft-deleted record |
| 405 | `METHOD_NOT_ALLOWED` | `Allow` header lists valid methods |
| 409 | `VERSION_CONFLICT` | stale `row_version`; response carries `current_row_version` |
| 409 | `EVENT_EXISTS`, `USERNAME_TAKEN`, `DUPLICATE_NAME`, `ALREADY_HANDLED`, `CANNOT_CHANGE_SELF` | conflicts |
| 413 | `PAYLOAD_TOO_LARGE`, `FILE_TOO_LARGE` | |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | JSON endpoints need `application/json` |
| 422 | `VALIDATION_FAILED` | `error.fields` lists every bad field |
| 429 | `TOO_MANY_ATTEMPTS`, `TOO_MANY_REQUESTS` | rate limited; `Retry-After` header |
| 500 | `SERVER_ERROR`, `PDF_INTEGRITY_ERROR` | details only in the server log |

Timestamps (`created_at`, `updated_at`, …) are **UTC ISO-8601 with `Z`** – show them in IST in the app.
`event_date` (`YYYY-MM-DD`) and `event_time` (`HH:MM`) are exactly what staff typed; no conversion.
Phone numbers: spaces, dashes and brackets are removed; result must be `+` optional, 10–14 digits.
Paging parameters: `page` (default 1), `per_page` (default 20, max 100).

**Roles:** `admin`, `staff`. ✅ = allowed.

## Authentication

| Endpoint | Auth | Body → Result |
|---|---|---|
| `POST /api/auth/login` | public | `{username, password, device_label?}` → `{token, token_type, expires_at, user}` |
| `POST /api/auth/logout` | any | revokes this token |
| `GET /api/auth/me` | any | `{user}` (`user.must_change_password` tells the app to show the change-password screen) |
| `POST /api/auth/change-password` | any | `{current_password, new_password}`; signs out all *other* devices |
| `POST /api/auth/forgot-password` | public | `{username}` → always `202` with the same message. Creates one pending request for the admin. 5 calls/hour/IP |

Forgot-password flow (users have no e-mail): user taps *Forgot Password* → admin sees the request under *Password reset requests* → admin sets a temporary password (`complete`) and tells the user → user signs in, is forced to choose a new password. A lost *admin* password is reset on the server with `tools/reset_admin_password.php`.

## Events

| Endpoint | Staff | Admin |
|---|:--:|:--:|
| `POST /api/events` create | ✅ | ✅ |
| `GET /api/events` list/search | ✅ | ✅ |
| `GET /api/events/{id}` | ✅ | ✅ |
| `PUT /api/events/{id}` | own events | ✅ |
| `DELETE /api/events/{id}` (soft) | ❌ 403 | ✅ |

`{id}` is the numeric `id` **or** the `event_uid`.

**Create / update body**
```json
{
  "event_uid": "optional UUID – lets the app retry safely; a repeat returns 409 EVENT_EXISTS",
  "customer_name": "ராமசாமி", "customer_phone": "98765 43210",
  "event_location": "கோயம்புத்தூர்", "event_date": "2026-12-28", "event_time": "09:30",
  "notes": "optional",
  "row_version": 1,                       // PUT only – the version you loaded
  "food_items": [ { "row_no": 1, "item_name": "இட்லி", "quantity": "200 pcs", "notes": "சூடாக", "catalog_item_id": 5 } ],
  "staff": [ { "staff_type": "cleaning", "name_or_count": "Kumar", "contact_number": "9123456780" } ]
}
```
* **Food rows:** at most **20** (the printed form). `row_no` 1–20 (defaults to position), no duplicates. Rows with no item/quantity/notes are skipped; quantity or notes without an item is an error. `catalog_item_id` is optional.
* **Staff:** `staff_type` ∈ `service_students`, `cleaning`; each at most once. Entries with neither value nor contact are skipped. `persons`, `ladies`, `management` and `driver` are retired: sending them returns 422. Rows already stored are kept and never rewritten.
* **Person counts:** `veg_count`, `non_veg_count`: whole numbers 1 to 100000, or `null` for "not selected". Optional; on update, an omitted key keeps the stored value and `null` clears it.
* **Responses:** event detail adds `veg_count`, `non_veg_count` and `legacy_persons` (`{name_or_count, contact_number}` or `null`, the unsplit count of an older record).
* **PUT replaces the whole form.** `row_version`, `food_items` and `staff` are required; send `[]` to clear a table deliberately. If another person saved first you get `409 VERSION_CONFLICT` – reload and merge. Everything happens in one transaction.
* The response of create/get/update is the full event: all fields above plus `id`, `event_uid`, `event_code` (`VS-2026-000042`), `row_version`, `created_by(_name)`, `updated_by(_name)`, `created_at`, `updated_at`, `current_pdf` (`{version,file_name,file_size,sha256}` or `null`).
* **DELETE** sets `deleted_at/deleted_by`; the rows stay in MySQL for the audit trail, but the event disappears from every endpoint (404) and from `v_event_list`.

**List item** (events/history): `id, event_uid, event_code, customer_name, customer_phone, event_location, event_date, event_time, created_by, created_by_name, created_at, updated_at, food_item_count, has_pdf`.

## History – always by `events.event_date`, never `created_at`

| Endpoint | Query | `period` returned |
|---|---|---|
| `GET /api/history/daily` | `date=YYYY-MM-DD` (default: today, India) | `{from: date, to: date, event_count}` |
| `GET /api/history/weekly` | `date=` any day of the week (default today) | Monday…Sunday of that week + `event_count` for the week |
| `GET /api/history/monthly` | `month=1-12`, `year=2000-2100` (default: current) | first…last day + `event_count` for the month |
| `GET /api/events` | `date`, `date_from`, `date_to` (optional) | – (no period) |

Common filters: `search` (customer name **or** phone, partial), `name`, `phone`, `date_from`, `date_to` (can only narrow the period), `sort=newest|oldest` (event date, then time), `page`, `per_page`.
Response: `{ period, events: [...], pagination: {page, per_page, total, total_pages} }`.
`period.event_count` is the whole period; `pagination.total` is after search filters. `%` and `_` in search text are literal.

## PDFs (stored outside the web root, served only through these endpoints)

| Endpoint | Description |
|---|---|
| `POST /api/events/{id}/pdfs` | `multipart/form-data`: `pdf` (file, required), `sha256` (optional – rejected if it does not match), `row_version` (optional – `409` if the event changed after the PDF was generated). Creates the next version and makes it current. → `201 {version, file_name, file_size, sha256, is_current}` |
| `GET /api/events/{id}/pdfs` | all versions, newest first |
| `GET /api/events/{id}/pdfs/{version\|current}` | PDF inline (`Content-Type: application/pdf`, `X-Content-SHA256` header) |
| `GET /api/events/{id}/pdfs/{version\|current}/download` | same, as attachment |
| `GET /api/events/{id}/pdfs/{version\|current}/verify` | `{valid, file_exists, expected_sha256, actual_sha256}` |

Accepted: real PDFs (starts `%PDF-`, ends `%%EOF`, MIME-sniffed) up to `PDF_MAX_BYTES` (5 MB). Files are saved as `YYYY/MM/<random>.pdf`; the SHA-256 is recomputed on every view/download and a damaged or missing file returns `500 PDF_INTEGRITY_ERROR` (and is logged) instead of bad data. Any signed-in user may upload/view PDFs of non-deleted events. The **original client form PDF** is *not* served by the API: it is bundled in the app (`assets/pdf/…`) unchanged.

## Food catalogue

| Endpoint | Who | Notes |
|---|---|---|
| `GET /api/food-catalog` | all | `?search=`; staff see active items only; admin may add `include_inactive=1` |
| `POST /api/food-catalog` | admin | `{name, default_unit?}` → 201; duplicate name (case-insensitive) → 409 |
| `PUT /api/food-catalog/{id}` | admin | `{name, default_unit?}` (omit unit to keep it) |
| `PATCH /api/food-catalog/{id}/status` | admin | `{is_active: true|false}` |

Items are never deleted; deactivating hides them from staff while old events keep their text.

## Users and administration (admin only)

| Endpoint | Body / notes |
|---|---|
| `GET /api/users`, `GET /api/users/{id}` | no password data is ever returned |
| `POST /api/users` | `{username, full_name, password, role?: staff, phone?}` – user must change the password at first login |
| `PUT /api/users/{id}` | any of `full_name, phone, role, is_active` |
| `PATCH /api/users/{id}/status` | `{is_active}` – deactivating signs the user out immediately |
| `PATCH /api/users/{id}/role` | `{role: admin|staff}` – effective immediately |
| `POST /api/users/{id}/reset-password` | `{temporary_password}` |
| `GET /api/password-reset-requests?status=pending|completed|rejected` | |
| `POST /api/password-reset-requests/{id}/complete` | `{temporary_password}` |
| `POST /api/password-reset-requests/{id}/reject` | |
| `GET /api/activity-logs` | `action`, `user_id`, `page`, `per_page` (≤100), newest first |

Safety rules: an admin cannot deactivate/demote or reset the password of **themselves** here (`409 CANNOT_CHANGE_SELF`); a request can be handled only once; every action above is written to `activity_logs` (no passwords/tokens are ever logged).
Logged actions: `auth.login`, `auth.logout`, `auth.login_failed`, `auth.login_inactive`, `auth.password_changed`, `auth.forgot_password`, `event.create|update|delete`, `pdf.upload`, `pdf.integrity_failed`, `catalog.create|update|activate|deactivate`, `user.create|update|password_reset|reset_request_completed|reset_request_rejected`, `user.create_cli`, `user.password_reset_cli`.

## What Flutter must do with this (for Stage 3+)

* Keep the token in `flutter_secure_storage`; on any `401` go to the login screen.
* If `user.must_change_password` is true, show Change Password before anything else.
* Load an event, edit, then `PUT` with the `row_version` you loaded; on `409` offer *Reload*.
* Generate a new `event_uid` (uuid package) per new event so a retry after a lost connection never duplicates it.
* After saving an event, generate the PDF on the device and `POST …/pdfs` with `sha256` and the saved event's `row_version`.
