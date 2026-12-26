# Changelog — Fruit Wholesale POS (Android)

All notable changes to **Fruit Wholesale POS (Android)** are documented in this file.

---

## [v1.2.5] — 2026-12-26 (Build `1.2.5+16`)

### ✨ New Features & Improvements
- **POS Billing — 3-Button Action Bar (`Other Payments` / `Non-Stock Bills` / `Settle Credit`)**:
  - Displayed **Other Payments**, **Non-Stock Bills**, and **Settle Credit** cleanly side-by-side in both Simple Mode and Classic Mode POS Billing with responsive scaled labels.
- **Settle Credit — Outstanding Customers Only Window**:
  - Opening **Settle Credit** (from POS Billing or Dashboard Quick Actions) opens a dedicated window displaying **only customers with an outstanding balance**, with instant search and a clear empty-state message when no customers owe a balance.
- **Exit Confirmation → Multi-Target Backup Window (`Backup to Drive` / `Backup to Local` / `Sync Firebase`)**:
  - Clicking **Backup & Exit** on the Exit Confirmation dialog now opens a dedicated **Backup Before Exit** window with 3 clear action buttons (**Backup to Drive**, **Backup to Local**, and **Sync Firebase**), live progress status, and an **Exit App** button.

### 🐛 Fixes & Cloud Sync Parity
- **Non-Stock Bills Cloud Sync**: Added `non_stock_bills` to both Firebase Cloud Sync (`firebase_sync_service.dart`) and Cross-Device Sync (`cross_device_sync_service.dart`) tables so Non-Stock Bills History syncs reliably between Android and Windows.
- **Updated `SECURITY.md` & `README.md`** to `v1.2.5`.

---

## [v1.2.4] — 2026-12-22 (Build `1.2.4+15`)

### ✨ New Features & Improvements
- **POS Billing — Replace "Settle Credit" with "Non-Stock Bills" + Non-Stock Bills History**:
  - Replaced the inline **Settle Credit** button in POS Billing (Simple & Classic modes) with **Non-Stock Bills**.
  - Added persistent **Non-Stock Bills History** (isolated in SQLite `v9` table `non_stock_bills` — never touches sales, stock, or invoice numbers) with **Select Date** filtering, one-tap **Reprint / Preview**, and **Remove from History**.
- **Stock In — Fruit Type Tiles & Quality Selection**:
  - Upgraded **Stock In** (Vendor Stock & Purchased Stock) to display selectable **Fruit Type Tiles** (with search filter & quick `+ Add Fruit Type`), plus a **Quality Selection** row (`Standard`, `Grade A`, `Grade B`, `Grade C`, `Ripe`, `Raw`) underneath; quality tags display on active Stock cards.
- **Vendors — Auto-Close Accordion & Vendor "Other Charges"**:
  - Selecting a vendor in the **Vendors** tab automatically closes any previously expanded vendor dropdown.
  - Whenever a vendor has stock, an **Other Charges** button (with Note & **Cash / Bank** selection) appears on their card: **Cash** deducts from **Cash in Hand** and adds to **Other Payments**; **Bank** records as a Bank Other Payment without reducing Cash in Hand.
- **Other Payments — `Vendors Labor Charge` vs `Others`**:
  - Added category selection in **Other Payments**: **`Vendors Labor Charge`** (lists **only vendors who have stocks** and automatically pre-loads into that vendor's next **Vendor Settlement**) and **`Others`** (general payee/expense), both supporting **Cash / Bank**.
- **Vendor Settlement — `Cash` or `Bank` Settlement Option**:
  - Added **Cash** vs **Bank** payment selection when settling a vendor: selecting **Cash** automatically deducts the settled net payable from **Cash in Hand** and records it in **Other Payments**; selecting **Bank** settles via Bank without affecting Cash in Hand.
- **Reports → Today's Sales Brief History — Red/Blue Credit & Partial Status**:
  - For **Credit** and **Partial** payee customers in **Today's Sales — Brief History**, invoices display in **Red** if the customer hasn't paid today and in **Blue** if paid (Cash & Bank bills keep default styling).

### 🔐 Security & Documentation
- Updated `SECURITY.md` and `README.md` to `v1.2.4` (covering Cash vs. Bank Cash-in-Hand isolation, Non-Stock Bills history isolation & Vendor Settlement audit trail).

---

## [v1.2.3] — 2026-12-19 (Build `1.2.3+14`)

### ✨ New Features & Improvements
- **Clear Stock (`Add as Damage` or `Remove`) & Damage Stock on Vendor Settlement**:
  - Removed the old Complete button in **Vendors → Stocks** and replaced it with a **Clear Stock** action offering **Add as Damage** (records damaged KG/boxes & optional reason) or **Remove** (deletes unused stock or clears remaining stock without damage).
  - Unsettled Vendor **Damage Stock** is automatically shown in the **Vendor Settlement** dialog and printed inside a dedicated **DAMAGE STOCK / නාස්ති තොග** section on the **Vendor Settlement Bill** (SQLite schema bumped to `v8`).
- **Today's Sale Report Print — Sold Items & Prices**:
  - Printing **Today's Sale** (and Daily Sales Brief History) in **Reports** now includes an itemized **Sold Items & Prices** breakdown alongside daily totals.
- **Rename Transport Charge → Other Charge**:
  - Renamed **Transport Charge / ප්‍රවාහන ගාස්තු** to **Other Charge / වෙනත් ගාස්තු** across POS Billing and receipts.
- **Auto-Select Single Active Stock in POS Billing**:
  - When only **1** active stock batch exists, POS Billing now automatically selects it without requiring manual selection.
- **Exit Confirmation with Backup Before Exit**:
  - Pressing Back to exit the app now prompts an **Exit Confirmation** dialog featuring a one-tap **Backup Before Exit** button alongside **Exit** and **Cancel**.

### 🐛 UI & Navigation Fixes
- **Fixed Vendors → Stocks Card Layout & TabBar Clipping**:
  - Fixed narrow vertically squished fruit titles on Stock cards, enabled scrollable centered TabBar labels so text is never clipped at Medium/Large phone font sizes, and added bottom list clearance so the **Stock In** button never covers the last card.
- **Fixed "Add to Bill" Button Shifting Left**:
  - Fixed the total preview row in both Simple Mode and Classic Mode so entering Weight and Unit Price no longer pushes the **Add to Bill** button to the left.
- **Fixed Classic Mode Payment Mode Labels Shifting Down**:
  - Replaced the cramped 4-column segmented bar with responsive **2×2 Payment Mode Tiles** (`FittedBox`) so Sinhala & English labels stay crisp and aligned even at Medium/Large phone font settings.
- **Fixed "Other Payments" Quick Action Redirect**:
  - Tapping **Other Payments** in Dashboard Quick Actions now navigates to POS Billing and opens the **Other Payments** dialog directly.

### 🔐 Security & Documentation
- Updated `SECURITY.md` and `README.md` to `v1.2.3` (documenting Backup Before Exit protection & Vendor Damage Stock audit trail).

---

## [v1.2.2] — 2026-12-17 (Build `1.2.2+13`)

### ✨ New Features & Improvements
- **Simple Mode POS Billing (`Simple` / `Classic` toggle in POS Billing AppBar)**:
  - Tap **Select Batch** to open a clean **Vendor Tiles → Fruit Type Tiles** popup (auto-selects automatically when a vendor has only 1 stock type).
  - **Price By (KG or Box)** selector defaults to **Per KG** automatically.
  - **Additional Charges popup box** for Labor Fee (Pro), Transport Fee (Pro), and Discount with live Grand Total.
  - **Pay Now popup box** with **4 Payment Mode Tiles** (`Cash`, `Bank` [Pro], `Credit` [+ Cheque if Pro], `Partial`), **Select Customer** bar (searchable + Temporary/Permanent quick add + optional Previous Credit Balance), Paid Amount, Balance Due & Save/Print actions.
- **Notifications (Bill Release & 3-Day License Expiry Reminder)**:
  - Native Android notifications (`POST_NOTIFICATIONS` + dedicated `Bill Releases` & `License Expiry Reminders` channels) notify whenever a bill is released and remind Full Access users when their license is expiring within **≤ 3 days**.
- **Other Payments — Print From History Only**:
  - Saving an **Other Payment** no longer auto-opens the print output immediately; vouchers can be viewed and printed anytime from **Other Payments History**.
- **Reports — Every Bill Opens Print Output**:
  - Tapping any bill, credit payment, item return, or other payment row across **every** Daily Sales Report section (Invoices, Total Sales, Cash Sales, Bank Sales, Credit Given / Cash Credit / Cheque Credit, Credit Collected, Returns, Other Payments) now opens its **Receipt Print/Share Preview** (including Customer + Shop copies for Cheque bills).
- **Company Logo Header for Shared Bills / B&W Header for Printing Only**:
  - Sharing a bill (**Share PNG** or **Share PDF**) now renders the color **Company Logo** as the receipt header, while the B&W **Thermal Print Header Image** is used exclusively for printing (Full Access only).

### 🔐 Security & Full Access Enforcement
- **Offline Backup Ownership Check (Phone Number OR Firebase UID)**:
  - Exported offline JSON backups now embed normalized **Phone Number** and **Firebase Auth UID** metadata. Restoring an offline backup verifies both and restores **only if at least one matches** the signed-in account.
- **Full Access Gating**:
  - Restricted **Old Credit History**, **Cheque Payments**, **Clear Shop Sale History**, and **Thermal Print Header Image** to **Full Access** users across both UI and business logic.
- **Updated `SECURITY.md`**: Documented `v1.2.2` security architecture including ECDSA P-256 `FW3` licensing, offline backup Phone/UID verification, hardened Firestore rules, and platform protections.

### 🐛 Bug Fixes
- **Fixed Android Installed App Version Showing `1.1.6`**: Replaced the hardcoded `versionName = "1.1.6"` in `android/app/build.gradle` with `flutter.versionName` so Android App Info always reports the true release version (`1.2.2`).

---

## [v1.2.1] — 2026-12-16 (Build `1.2.1+12`)

### ✨ New Features & Improvements
- **Admin-Authorized Clear Shop Sales History (Settings + POS License Notification)**:
  - Added **Clear Shop Sales History** in Settings — sends an authorization request to **POS License** (`pos_clear_requests/{deviceId}`), triggers a high-priority Android notification & red alert badge in POS License, and only unlocks clearing once the Admin taps **Approve Clear**.
  - Clears sales, stock batches, returns, settlements, payments, old credit entries & resets customer balances while keeping Vendors, Customers, Fruit Catalog, Settings & License intact (one-time approval token).
- **2 Bill Share Methods (Share PNG & Share PDF)**:
  - Completed Bill & Receipt Preview dialogs now include dedicated **Share PNG** and **Share PDF** buttons alongside Print.
- **Live Bill Font Size Slider in Test Print Preview**:
  - Added a live **Bill Font Size (80% – 140%)** slider inside **Settings → Test Print (Preview Test Before Print)** right next to Print Contrast — re-renders the preview live and applies across all printed bills.
- **App Branding Enabled by Default**:
  - Enabled `showBrandingFooter` (`Fruit Wholesale POS by Harshana / Contact +94750750651`) by default on fresh installs (Full Access users can still toggle it off in Settings).
- **Separate Cash Credit & Cheque Credit History in Reports**:
  - Daily Sales Report now splits **Credit Given** into dedicated **Cash Credit** and **Cheque Credit** rows & brief histories (showing Cheque No, open balance & print report option).
- **POS Billing Tile-Based Vendor → Fruit Selector (Auto-Select)**:
  - Upgraded stock batch selection to fast 2-step clickable **Vendor Tiles → Fruit Type Tiles**. When a selected vendor has only **one** available stock batch, it is **auto-selected automatically**.
- **POS Billing Customer Picker Fix + Quick Add New Customer (Temporary or Permanent)**:
  - Fixed the bug where tapping the Customer Bar immediately opened the keyboard and blocked selecting customers.
  - Added **+ Add New Customer** directly inside the POS Billing customer picker with **Temporary (This Bill Only)** and **Permanent (Save to Customers)** modes.
- **Remove Customer Option (Full Access Only)**:
  - Added a Full Access **Remove Customer** button in the Customers screen (keeps historical bills and reports intact).

---

## [v1.2.0] — 2026-12-16 (Build `1.2.0+11`)

### 🔐 Major Security Hardening
- **Asymmetric ECDSA P-256 Offline License Keys (`FW3`)**:
  - Upgraded license verification to pure-Dart **ECDSA P-256** asymmetric cryptography (`FW3-YYYYMMDD-<86-char Base64URL>`). Only the public key is embedded in the POS app so license keys cannot be forged offline.
  - Auto-trials now use `TRIAL-YYYYMMDD-...` keys strictly capped to ≤ 7 days, while existing v1/v2 keys remain backward-compatible through `2027-12-16`.
- **Hardened Cloud Firestore Rules & Authenticated Cross-Device Sync**:
  - Cross-Device Sync (`pos_phone_sync/{phoneKey}`) now authenticates with Firebase Auth Bearer tokens and enforces `owner_uid == request.auth.uid`, isolating every shop's synced database strictly to its owner.
  - License registry (`pos_licenses/{deviceId}`) blocks collection scraping (`list` restricted to verified admin only), prevents un-revoking, resetting `trial_used`, tampering with admin comments, or self-granting plans > 7 days.
- **Salted SHA-256 App Lock PINs, Lockout & Backup Exclusion**:
  - 4-digit App Lock PINs are stored as salted SHA-256 hashes (legacy plaintext PINs auto-migrate on unlock), automatically excluded from JSON/Drive/Firebase backups, and protected by a **30-second cooldown after 5 failed attempts**.
- **Auto-Updater, Manifest & Backup Storage Hardening**:
  - In-app APK updater now enforces HTTPS GitHub download hosts (`github.com` / `*.githubusercontent.com`), strict filename sanitization, and cache-directory path containment.
  - Set `android:allowBackup="false"` and `android:usesCleartextTraffic="false"` in `AndroidManifest.xml`.
  - Restricted restored branding image extensions strictly to `.png`, `.jpg`, `.jpeg`, and `.webp`.
  - Removed `google-services.json` from Git tracking and added `GOOGLE_SERVICES_JSON_B64` secret injection in CI.

### ✨ New Features & Improvements
- **Today's Payments Filter in Other Payments History**: Added a **Today / All** quick toggle in Other Payments History (with filtered count & total summary).
- **CI/CD Upgrade**: Upgraded GitHub Actions workflows to Node 24 (`actions/checkout@v6`, `actions/setup-java@v5`, `actions/upload-artifact@v6`).

---

## [v1.1.6] — 2026-12-15 (Build `1.1.6+10`)

### ✨ New Features & Improvements
- **Cheque Payment Option under Credit Billing (2-Bill Print + Shop Copy Signature Space)**:
  - When selecting **Credit** payment in POS Billing, toggle **Cheque Payment** (with optional Cheque No / Bank).
  - Automatically generates and prints **2 distinct bills**:
    1. **Customer Copy** (`*** CUSTOMER COPY ***`)
    2. **Shop Copy** (`*** SHOP COPY ***`) featuring a dedicated **Customer Signature** space placed cleanly between the bill end and the receipt footer.
  - Cheque bills display a `[CHEQUE]` badge in Recent Bills & Customer Ledgers and support reprinting both copies.
- **Old Credit History in Customers & Credit Log**:
  - Added **Old Credit History** option in the Customers top bar and inside every customer's ledger sheet (3 tabs: **Old Credit History**, **Credit Invoices**, **Payments** + **Print History**).
  - Record pre-existing / opening **Old Credit** entries (`#OC-1001`) with amount, date, and notes — automatically updates the customer's outstanding balance and syncs across backups & Firebase.
- **Optional Customer Credit Balance on Bill**:
  - When selecting a registered customer with an outstanding balance in POS Billing, an optional **"Include Customer Credit Balance on Bill"** checkbox appears.
  - When enabled, the printed bill displays **Previous Credit Balance** and **Total Outstanding Balance** (without double-counting the old balance).

### 🐛 Bug Fixes & Code Audit Improvements
- **Safe Cross-Version Backup Restore**: `DatabaseService.importDatabaseFromMap` now inspects live table columns via `PRAGMA table_info` before inserting rows, preventing schema mismatch errors when restoring backups across versions.
- **Printed Daily Sales Report Bank Row**: Added `Bank Sales` line to the printed thermal Daily Sales Report receipt.
- **Customer Cross-Device Sync Fix**: Adding or editing a customer now triggers background Firebase / Cross-Device sync immediately.

---

## [v1.1.5] — 2026-12-14 (Build `1.1.5+9`)

### ✨ New Features & Improvements
- **Split Vendor Bill in Vendor Settlement**:
  - Choose **All Unsettled**, **Split by Stock Date**, or **Custom Stock Selection** (per-item checkboxes) when settling a vendor. Unselected items remain unsettled for separate settlement bills. Works together with **Keep Current / Edit**.
- **Non-Stock Bill Print Option**:
  - New standalone **Non-Stock Quick Bill** screen accessible from POS Billing & Dashboard Quick Actions with editable **Item Name**, **Quantity**, **Price**, and **Box Count**. Prints directly with **no invoice number** and does not affect stock or financial records.
- **Bank Payment Mode & Bank Details (Full Access Only)**:
  - Added **Bank** payment option in POS Billing (Full Access only) and **Bank Sales** tracking in Daily Sales Reports.
  - Added **Bank Details** configuration in Settings (`Bank Name`, `Account Holder`, `Account Number`, `Branch`, and `Always Print Bank Details on Bills`). Bank details auto-print on Bank bills.
- **User Agreement Confirmation on First Launch**:
  - Added mandatory **User Agreement & Terms of Use** confirmation screen when first opening the app (also viewable anytime from Settings).
- **Recent Bills: Today's Full Bills Mode**:
  - Added **Today's Full Bills** toggle in Dashboard Recent Bills and in Settings (`5 / 10 / 20 / Today's Full Bills`) to view every bill issued today without truncation.
- **Smart Batch ID Format (`VendorName-MM/DD-NN`)**:
  - Batch IDs now automatically format as `VendorName-MM/DD-NN` (e.g., `UG-12/14-03` for Vendor `UG`'s 3rd stock entry on Dec 14) and auto-refresh when switching or adding a Vendor.
- **Expanded Quick Actions**:
  - Added more customizable Quick Actions in Settings & Dashboard: **Non-Stock Bill**, **Other Payments**, **Add Vendor**, **Add Customer**, **Settings**, and **Sync Now**.
- **Receipt Footer Rules (Free Tier vs Full Access)**:
  - Custom receipt footer is now strictly **Full Access only**.
  - **Free Tier** receipts automatically display:
    `Fruit Wholesale POS by Harshana` / `Contact +94750750651`.
  - **Full Access** users can enable or disable this app branding footer in **Settings**.
- **Complex v2 Offline License Keys**:
  - Upgraded license keys to high-entropy **v2 format** (`FW2-YYYYMMDD-XXXX-XXXX-XXXX-XXXX-CC`) with 2-round SHA-256 + Base32 + checksum while remaining 100% backward-compatible with v1 legacy keys.

### 🐛 Bug Fixes
- **Same-Day Credit Settlement Accounting**: When customer credit issued today is settled on the same day, the settled amount is automatically removed from **Credit Given** and moved to **Cash Sales** (without double-counting **Cash in Hand**).
- **2nd Phone Number Cross-Device Sync Fix**: Adding or editing a 2nd phone number (or shop profile / bank details / footer) on Android now pushes automatically via Cross-Device Sync to Windows (and vice versa).
- **GitHub Patch Update Checker Fix**: Fixed Check for Updates querying `/releases/latest` (which missed patch releases like `v1.1.4_patch_03`). Now scans `/releases?per_page=15` with `Cache-Control: no-cache` and selects the highest semantic+patch release.

---

## [v1.1.4_patch_02] — 2026-12-13 (Build `1.1.4+8`)

### ✨ New Features & Improvements
- **New Official App Logo**: Replaced the default launcher icon (`mipmap-mdpi` through `mipmap-xxxhdpi` + round icons) and default in-app logo with the new **Fruit POS Wholesale System** logo.
- **Vendor Settlement Editing (`Keep Current` or `Edit`)**:
  - When settling a vendor account, choose **Keep Current** or switch to **Edit** to adjust **Stock (Kg/Boxes)**, **Stock Price (Rs.)**, and **Commission (Rs.)** per item with live recalculation of Gross Sales, Vendor Share, and Net Payable.
- **Clickable Dashboard Tiles (Brief History)**:
  - Tap **Today's Sales**, **Today's Commission**, **Cash in Hand**, or **Total Credit Outstanding** on the Dashboard to inspect a detailed brief history popup.
- **Vendor Settlement Quick Action + Quick Actions Edit Mode**:
  - Added **Vendor Settlement** button to Dashboard **Quick Actions**.
  - Added **Customize Dashboard Quick Actions** in **Settings** to toggle which Quick Action buttons appear on the Dashboard.
- **GitHub Releases Link in Check for Updates**:
  - Added an **Open GitHub Releases** button directly inside the **Check for Updates** dialog.
- **Themes Exclusive to Full Access**:
  - All Theme options (**Day / Dark / AMOLED**, **Theme Colors**, and **Button Shapes**) are now strictly gated to **Full Access** users.
- **Security Policy (`SECURITY.md`)**:
  - Added official `SECURITY.md` covering supported versions, responsible vulnerability reporting, offline storage, Firebase/Drive isolation, and PIN App Lock best practices.

---

## [v1.1.4_patch_01] — 2026-12-13 (Build `1.1.4+7`)

### ✨ New Features
- **Cross-Device Sync (Same Phone Number — 2 Android, 2 Windows, or Android + Windows)**:
  - Added **Cross-Device Sync** in **Settings → Online Backups & Cloud Sync** (Full Access).
  - Devices logged in with the **same phone number** automatically sync their database (vendors, stocks, customers, bills, returns, settlements, and payments) via Firebase (`pos_phone_sync/{phone}`).
  - First device automatically registers as the **Main Device**; adding another device automatically syncs from the Main Device as a **Linked Device** while preserving its own local printer & theme hardware settings.
  - Added **Set as Main Device** button in Settings to promote any device to be the authoritative Main Device, plus **Sync Devices Now** and automatic 30-second background sync polling.
- **AMOLED Pure Black Theme**:
  - Added **AMOLED** alongside **Day** and **Dark** in **Settings → Theme Mode** (and quick-cycle in the Dashboard AppBar) with true `#000000` black backgrounds and hairline card borders.

### 🐛 Bug Fixes & Code Audit
- Fixed `AppUpdateService.compareVersions` so patch versions such as `1.1.4_patch_01` compare accurately (`1.1.4 < 1.1.4_patch_01 < 1.1.5`).
- Preserved local device role (`isMainDevice`), cross-device sync state, and hardware printer settings when restoring cross-device snapshots.
- Updated `firestore.rules` with `pos_phone_sync/{phoneKey}` support.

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
