# Security Policy — Fruit Wholesale POS

## Supported Versions

Security fixes and patches are actively provided for the latest release line across **Android (`Fruit-Wholesale-POS`)**, **Windows Desktop (`Fruit-Wholesale-POS-Windows`)**, and **POS License Admin (`POS-license-`)**:

| Version | Supported | Notes |
| --- | :---: | --- |
| `v1.2.4` | ✅ Yes | Current release — ECDSA P-256 licensing, offline backup Phone/UID verification, Cash/Bank accounting audit trail, Exit Backup protection |
| `v1.2.0` – `v1.2.3` | ⚠️ Upgrade | Please upgrade to `v1.2.4` for Cash vs. Bank Cash-in-Hand isolation, Non-Stock Bills history & Vendor Settlement audit trail |
| `< v1.2.0` | ❌ No | End of support; legacy symmetric licensing & older cloud rules — upgrade immediately |

---

## Reporting a Vulnerability

If you discover a security vulnerability in **Fruit Wholesale POS** (Android or Windows Desktop), please report it responsibly rather than opening a public GitHub issue:

- **GitHub Private Security Advisory (Preferred)**: Use the **Security → Advisories → Report a vulnerability** button on this repository.
- **Direct Contact**: SMS / WhatsApp `+94750750651` with a brief summary and reproduction steps.

### What to Include in Your Report
1. Affected platform (**Android APK**, **Windows `.exe` / `.jar`**, or **POS License**) and exact app version (e.g. `v1.2.4`).
2. Clear steps to reproduce the issue or proof-of-concept details.
3. Potential impact (e.g. local data exposure, cloud sync isolation, backup ownership bypass, receipt/printer command injection, licensing bypass).

### Response Timeline
- **Initial acknowledgement**: Within **48 hours**
- **Status update & triage**: Within **5 business days**
- **Patch release**: Critical issues are prioritized for an immediate patch release

---

## Security Architecture & Controls (`v1.2.4`)

### 1. Asymmetric ECDSA P-256 Offline Licensing (`FW3`)
- Full Access and trial license keys use **ECDSA P-256 (`NIST P-256` / `SHA-256`)** asymmetric signatures bound to each device's unique Device ID (`Settings.Secure.ANDROID_ID` on Android / hardware-derived ID on Windows) and expiration date.
- Client POS apps embed **only the public key** for 100% offline signature verification — the private signing key is stored exclusively inside GitHub Actions Secrets (`LICENSE_PRIVATE_KEY_HEX`) for the **POS License** admin app.
- Cloud license synchronization (`pos_licenses/{deviceId}`) enforces admin revocations and supports automatic 3-day expiry reminder notifications.

### 2. Offline Backup Ownership Verification & Safe Exit (`v1.2.2` – `v1.2.3`)
- Every offline JSON backup stamps the exporting account's normalized **Phone Number** (`backup_owner_phone_normalized`) and **Firebase Auth UID** (`backup_owner_uid`).
- During offline backup restoration, the app checks **both Phone Number and Firebase UID** and restores **only if at least one matches** the signed-in account — preventing unauthorized cross-shop restoration of exported backups.
- **Exit Confirmation with Backup Before Exit (`v1.2.3`)**: Pressing Back to exit prompts confirmation with a one-tap **Backup Before Exit** action to safeguard shop data against accidental data loss.
- **Vendor Damage Stock & Cash/Bank Settlement Audit Trail (`v1.2.3` – `v1.2.4`)**: Clearing unsold stock as **Damage** records damaged KG/boxes and reason in SQLite (DB schema `v9`), Vendor Labor Charges link directly to settlements without double-deduction, and Cash vs. Bank payment methods on Vendor Settlements and Other Charges isolate physical **Cash in Hand** accurately while preserving full payment history.
- **Non-Stock Bills History Isolation (`v1.2.4`)**: Standalone Non-Stock Bills are persisted in an isolated `non_stock_bills` table (with date filtering and explicit deletion) without ever modifying official invoice numbers, stock balances, or sales reports.
- Local security credentials (`app_lock_pin`, `app_lock_enabled`, `license_key`, and device sync metadata) are stripped from backups and never overwritten on restore.

### 3. Cloud Isolation & Admin Authorization (Firebase & Google Drive)
- **Private Firebase Backups (`pos_accounts/{uid}`)**: Authenticated via Google Sign-In / Firebase Auth and strictly isolated per user UID in [firestore.rules](firestore.rules) (`request.auth != null && request.auth.uid == userId`).
- **Authenticated Cross-Device Sync (`pos_phone_sync/{phoneKey}`)**: Requires Firebase Authentication (`request.auth != null`) and enforces owner-UID room binding on creation and updates.
- **Admin-Authorized Clear Shop Sales History (`pos_clear_requests/{deviceId}`)**: Restricted to Full Access accounts and requires explicit approval from the authorized Admin email inside the **POS License** app before shop transaction history can be cleared.
- **Google Drive Cloud Backups**: Requests only the least-privilege `drive.file` scope (restricted strictly to files created by Fruit Wholesale POS inside the `Fruit Wholesale POS Backups` folder).
- **Secrets Hygiene**: `android/app/google-services.json` is excluded from version control and injected securely via GitHub Actions Secret (`GOOGLE_SERVICES_JSON_B64`).

### 4. Device-Level & Platform Hardening
- **Salted SHA-256 PIN App Lock**: 4-digit PINs are stored as salted `SHA-256` hashes (`sha256_pin:<salt>:<digest>`) with automatic legacy migration and **5-attempt / 30-second lockout** protection.
- **Android Manifest Hardening**: `android:allowBackup="false"` and `android:usesCleartextTraffic="false"` prevent ADB backup extraction and plaintext HTTP downgrades.
- **Hardened In-App Auto-Updater**: Strictly validates HTTPS download URLs against trusted GitHub release hosts (`github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`) and requires `.apk` file extensions before download/installation.
- **File & Export Safety**: Branding image extensions are strictly whitelisted (`.png`, `.jpg`, `.jpeg`, `.webp`) with path-traversal protection, and CSV exports sanitize spreadsheet formula prefixes (`=`, `+`, `-`, `@`).
- **Official Releases**: Always download APKs and Windows executables exclusively from:
  - Android: `https://github.com/Kadiya99/Fruit-Wholesale-POS/releases`
  - Windows: `https://github.com/Kadiya99/Fruit-Wholesale-POS-Windows/releases`
