# Changelog — Fruit Wholesale POS (Android)

All notable changes to **Fruit Wholesale POS (Android)** are documented in this file.

---

## [v1.1.4] — 2026-12-13 (Build `1.1.4+6`)

### ✨ New Features & UI Improvements
- **Custom Themes (Theme Colors & Button Shapes)**:
  - Pick from 8 preset accent colors or enter any custom 6-digit hex color (`#RRGGBB`) in **Settings** to re-theme the entire app live.
  - Customize **Button Shape** across the app (**Square**, **Soft**, **Rounded**, **Pill**).
- **Cleaner Dashboard Header**:
  - Removed the Hamburger (`☰`) icon from the Dashboard AppBar for a cleaner shop header (tapping your shop logo or shop name still opens the navigation drawer).
- **Recent Bills Sorting, Display Limit & Localized Walk-in Name**:
  - Sort **Recent Bills** by **Date**, **Name**, or **Invoice Number** in **Ascending** or **Descending** order.
  - Shows a maximum of **5** Recent Bills by default; customize the limit in **Settings** (**5**, **10**, or **20** bills).
  - Walk-in Customer bills in **Recent Bills** automatically display in your currently selected language (`සාමාන්‍ය ගැනුම්කරු` / `Walk-in Customer`).
- **Renamed "Labor Payment" to "Other Payments"**:
  - Updated labels across POS Billing, History, Reports, and Receipts to **Other Payments** (`වෙනත් ගෙවීම්`) while keeping full database and backup compatibility.
- **Dedicated Google Drive Backup Folder**:
  - Google Drive backups are now automatically organized inside a dedicated **`Fruit Wholesale POS Backups`** folder in your Google Drive (legacy root backups remain restorable).
- **Configurable Automatic Firebase Sync by Bill Count**:
  - Automatically syncs to Firebase after issuing bills based on your chosen interval in **Settings** (**Every 1, 3, 5, or Custom** bills).
- **Inline "Add Vendor" & "Add Fruit Type" Inside Stock In**:
  - Inside **Vendors → Stock In** (for **both** *Vendor Stock* and *Purchased Stock*), quickly add a new **Vendor** or a new **Fruit Type** right inside the dialog and auto-select it immediately.

---

## [v1.1.3] — 2026-12-11 (Build `1.1.3+5`)

### ✨ New Features
- **Firebase Cloud License Sync & Auto-Restore on Reinstall**:
  - Active license keys are automatically saved to Firebase Firestore (`pos_licenses/{deviceId}`).
  - After reinstalling or reopening the app, entering your phone number and tapping **Continue** automatically checks Firebase, verifies your saved license, and unlocks **Full Access** straight into the app.
  - New users continuing without a key are registered as **Pending** in Firebase so they appear immediately in the companion **POS License** app.
  - Quiet startup license check automatically unlocks **Full Access** as soon as the admin issues a key remotely.
- **Automatic Update Check & In-App APK Installer (Hamburger Menu)**:
  - Automatically checks GitHub Releases on startup for newer versions.
  - Added **Check for Updates** in the Dashboard **Hamburger Menu** (`Drawer`) with release notes, live APK download progress, and native Android Package Installer (`FileProvider`).

---

## [v1.1.2] — 2026-12-11 (Build `1.1.2+4`)

### ✨ New Features
- **USB OTG Thermal Printing (Native Android USB Host)**:
  - Print Sinhala & English ESC/POS receipts directly over a USB OTG cable with zero third-party printer apps required.
  - Added **USB** alongside **Wi-Fi** and **Bluetooth** in both **Settings** and the **Initial Setup Wizard**, with a USB Printer picker (`VID:PID`), auto-detection for single connected USB printers, and Android 8–15 runtime USB permission handling.
- **Purchased Stock & Stocks Management**:
  - Renamed **Batch / Lots** to **Stocks** with quick filter tabs (**All / Vendor Stock / Purchased Stock**).
  - Tapping **Stock In** now prompts you to choose between **Vendor Stock** (consignment commission) and **Purchased Stock** (direct shop purchase with supplier and cost tracking).
- **Purchased History in Reports**:
  - Added a dedicated **Purchased History** tab in Reports showing total purchased cost, lot details, date filtering (**All Dates / Selected Date**), and thermal **Print Report** support.
- **POS Billing Discount**:
  - Added a **Discount (Rs.)** field directly in **POS Billing**, reflected on the invoice total, thermal receipts, and Daily Sales reports.
- **Inline Labor Payment (with History) & Settle Credit**:
  - Moved **Labor Payment** and **Settle Credit** (renamed from *Extra Credit Paid*) directly into **POS Billing** and removed the floating quick-payment bubble.
  - Added a **History** button inside **Labor Payment** to review past vouchers.
- **Clickable Daily Sales Brief History + Print Report**:
  - Tap any row in the **Daily Sales Report** to inspect its detailed **Brief History** and print a thermal summary report directly.

### 🔧 Improvements & UI Simplifications
- **Simplified Vendor List**:
  - The **Vendors** screen now displays a clean list of vendor names; tap any vendor to expand details, remaining stock, net payable, and actions.
- **Simplified Vendor Statement**:
  - Streamlined the **Vendor Statement** report into a clean list; tap any vendor to open their **Brief History** and print statement.
- **Smarter Recent Bills on Dashboard**:
  - Recording a customer credit payment now automatically updates the paid/settled status on **Recent Bills**.
  - Bills with processed item returns are automatically removed from **Recent Bills**.
- **Cloud Backup Reliability**:
  - Improved Firebase & Google Drive error diagnostics and in-app logging.

---

## [v1.1.1] — 2026-12-10 (Build `1.1.1+3`)
- Per-user Firebase Firestore account isolation (`pos_accounts/{uid}`) with strict security rules.
- Permanent release signing keystore SHA-1 configured in `google-services.json` for Google Sign-In & Google Drive backup.
- Added in-app **App Logs & Diagnostics** viewer and APK SHA-1 viewer in Settings.

## [v1.1.0] — 2026-12-10 (Build `1.1.0+2`)
- Added **Google Firebase** online database sync and **Google Drive** cloud backup/restore.
- Added **Phone Sign-In** screen with unique Android Device ID (`ANDROID_ID`), SMS licensing instructions (`+94750750651`), and offline 365-day SHA-256 annual license verification (**Free Tier** vs. **Full Access**).
