# Security Policy — Fruit Wholesale POS

## Supported Versions

Security fixes and patches are actively provided for the latest release line across both **Android (`Fruit-Wholesale-POS`)** and **Windows Desktop (`Fruit-Wholesale-POS-Windows`)**:

| Version | Supported | Notes |
| --- | :---: | --- |
| `v1.1.4_patch_02` | ✅ Yes | Current release — receives security & bug-fix patches |
| `v1.1.4_patch_01` / `v1.1.4` | ⚠️ Upgrade | Please upgrade to `v1.1.4_patch_02` |
| `< v1.1.4` | ❌ No | End of support; upgrade to the latest release |

---

## Reporting a Vulnerability

If you discover a security vulnerability in **Fruit Wholesale POS** (Android or Windows Desktop), please report it responsibly rather than opening a public GitHub issue:

- **GitHub Private Security Advisory (Preferred)**: Use the **Security → Advisories → Report a vulnerability** button on this repository.
- **Direct Contact**: SMS / WhatsApp `+94750750651` with a brief summary and reproduction steps.

### What to Include in Your Report
1. Affected platform (**Android APK** or **Windows `.exe` / `.jar`**) and exact app version (e.g. `v1.1.4_patch_02`).
2. Clear steps to reproduce the issue or proof-of-concept details.
3. Potential impact (e.g. local data exposure, cloud sync isolation, receipt/printer command injection, licensing bypass).

### Response Timeline
- **Initial acknowledgement**: Within **48 hours**
- **Status update & triage**: Within **5 business days**
- **Patch release**: Critical issues are prioritized for an immediate patch release (e.g. `v1.1.4_patch_XX`)

---

## Security Architecture & Best Practices

### 1. Offline-First Local Storage
- All POS records (sales, vendors, stock batches, customer credit ledgers, settlements, and returns) are stored locally on the device (`SQLite` on Android, local JSON store on Windows) and never transmitted unless you explicitly enable cloud backup or cross-device sync.

### 2. Cloud Isolation (Firebase & Google Drive)
- **Private Firebase Backups (`pos_accounts/{uid}`)**: Authenticated via Google Sign-In / Firebase Auth and strictly isolated per user UID in [firestore.rules](firestore.rules) (`request.auth != null && request.auth.uid == userId`).
- **Google Drive Cloud Backups**: Requests only the least-privilege `drive.file` scope (access restricted strictly to files created by Fruit Wholesale POS inside the dedicated `Fruit Wholesale POS Backups` folder).
- **Cross-Device Sync (`pos_phone_sync/{phoneKey}`)**: Intended for linking multiple devices belonging to the same shop/phone number. Only enable Cross-Device Sync on devices you control, and always verify your **Main Device** role in **Settings**.
- **Firestore Security Rules**: Keep your Firebase project's `firestore.rules` synchronized with the repository's `firestore.rules` and never expose admin service account keys in client builds.

### 3. Licensing & App Integrity
- Annual and trial license keys are cryptographically bound to each device's unique Device ID (`Settings.Secure.ANDROID_ID` on Android / hardware-derived ID on Windows) using `SHA-256` with offline verification and expiration enforcement.
- Only download APK and Windows `.exe` / `.jar` releases from the official GitHub Releases pages:
  - Android: `https://github.com/Kadiya99/Fruit-Wholesale-POS/releases`
  - Windows: `https://github.com/Kadiya99/Fruit-Wholesale-POS-Windows/releases`

### 4. Device-Level Protection
- **Full Access** users are strongly encouraged to enable the built-in **4-Digit PIN App Lock** (with **Lock on Background** enabled on Android) to prevent unauthorized access to sales reports, settlements, and settings.
- Keep regular offline JSON or Google Drive backups before performing major updates or switching devices.
