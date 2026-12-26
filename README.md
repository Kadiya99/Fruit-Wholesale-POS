# 🥭 Fruit Wholesale POS — Android (`v1.2.5`)

![Version](https://img.shields.io/badge/version-1.2.5-1B7F4B)
![Platform](https://img.shields.io/badge/platform-Android-3DDC84)
![Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B)
![Languages](https://img.shields.io/badge/UI-%E0%B7%83%E0%B7%92%E0%B6%82%E0%B7%84%E0%B6%BD%20%7C%20English-orange)
![License](https://img.shields.io/badge/license-Proprietary%20(All%20Rights%20Reserved)-red)

An offline-first Android Point-of-Sale (POS) application built for Sri Lankan wholesale fruit markets (such as Dambulla Dedicated Economic Centre). Designed around the **10% commission wholesale model**, with full **Sinhala & English** UI, **Simple & Classic POS Billing modes**, **Wi-Fi, Bluetooth & USB OTG ESC/POS thermal receipt printing**, **per-customer isolated Firebase Cloud Sync, Cross-Device Sync & Google Drive Backup**, and **offline-verifiable ECDSA P-256 licensing**.

---

## ✨ Key Features

### 1. POS Billing (`Simple Mode` & `Classic Mode`) & Commission Engine
- **Simple Mode POS Billing (`v1.2.2` – `v1.2.3`)**: Toggleable directly from the POS Billing AppBar:
  - **Auto-Select Single Stock (`v1.2.3`)**: Automatically selects the stock batch when only 1 active stock batch exists — no manual tap needed.
  - **Popup Batch Picker**: Tap **Select Batch** to choose **Vendor Tiles → Fruit Type Tiles** (auto-selects immediately when a vendor has only 1 stock type).
  - **Default Price By KG**: Price basis defaults to **Per KG** with quick switching to **Per Box** for box stock.
  - **Additional Charges Popup**: Clean popup dialog for Labor Fee *(Full Access)*, **Other Charge** *(Full Access)*, and Discount.
  - **Pay Now Popup**: 4 visual **Payment Mode Tiles** (**Cash**, **Bank** *[Full Access]*, **Credit**, **Partial**) + **Select Customer** bar + Save & Preview / Save & Print.
  - **Responsive Classic Mode (`v1.2.3`)**: Spacious 2×2 Payment Mode tiles & non-shifting **Add to Bill** layout designed for Medium/Large system font sizes.
- **KG & Boxes/Crates Billing**: Sell by KG or Boxes (default Per KG, optional Per Box) with live stock deduction, oversell prevention, and automatic **10% commission / 90% vendor payable** split.
- **Flexible Payment Modes**:
  - **Cash**, **Bank** *(Full Access, with optional printable Bank Details)*, **Credit**, and **Partial Payment**.
  - **Cheque Credit Billing** *(Full Access)*: Prints **2 copies** — **Customer Copy** + **Shop Copy** (with a dedicated **Customer Signature** space between the bill end and receipt footer).
  - **Optional Previous Credit Balance on Bill**: Show customer's prior outstanding balance and new total due on printed bills without double-counting.
  - **Same-Day Credit Settlement Rule**: Credits settled the same day automatically shift from Credit Given to Cash Sales without double-counting Cash in Hand.
- **Smart Customer Picker**: Instant searchable customer list, **+ Add New Customer** (**Temporary** for this bill only or **Permanent** saved to DB), Walk-in Customer support, and credit limit warnings.
- **3-Button POS Quick Bar (`Other Payments` / `Non-Stock Bills` / `Settle Credit`) (`v1.2.5`)**:
  - **Other Payments**: Record **Vendors Labor Charge** (lists only vendors with stocks and automatically adds to their next **Vendor Settlement**) or general **Others** payments (Cash or Bank).
  - **Non-Stock Bills with History**: Print ad-hoc item bills (editable Item Name, Qty, Price, Box Count) with **no invoice number** and zero impact on stock or sales, plus **Non-Stock Bills History** (**Select Date**, Reprint, **Remove from History**, and Cloud Sync).
  - **Settle Credit**: Opens a dedicated **Settle Credit — Outstanding Customers** window showing **only customers with an outstanding balance** for fast one-tap settlement.
- **Bill Sharing (PNG & PDF) with Color Company Logo**: Share completed bills and receipts as **PNG** or **PDF** with your color **Company Logo** as the receipt header.

### 2. Notifications (`v1.2.2`)
- **Bill Release Notifications**: Native Android notification whenever a new POS bill is issued.
- **3-Day License Expiry Reminder**: High-priority reminder notification when your Full Access license is expiring within **≤ 3 days**.

### 3. Vendors, Stocks & Customers
- **Simplified Accordion Vendor List, Stock-In Fruit Tiles + Quality & Vendor Other Charges (`v1.2.4`)**: Selecting a vendor automatically closes other vendors' dropdowns; vendors with stock get a dedicated **Other Charges** button with note (Cash deducts from Cash in Hand & adds to Other Payments; Bank logs as Bank Other Payment). **Stock In** uses selectable **Fruit Type Tiles** with **Quality Selection** (`Standard / Grade A / Grade B / Grade C / Ripe / Raw`) underneath, quick **+ Add Vendor** / **+ Add Fruit Type**, and smart `VendorName-MM/DD-NN` batch IDs for both **Vendor Stock** and **Purchased Stock** (`PUR-...`, 0% commission).
- **Clear Stock (`Add as Damage` or `Remove`) & Damage Stock on Vendor Settlement (`v1.2.3`)**: Replaced the old Complete button with **Clear Stock** — record leftover unsold fruit as **Damage** (automatically itemized in the **Vendor Settlement Bill**) or **Remove** directly.
- **Split, Editable & Cash/Bank Vendor Settlements (`v1.2.4`)** *(Full Access)*: Automatically includes unsettled **Vendors Labor Charges**, lets you settle all/by-date/custom stock with editable price/commission/qty, and choose **Cash** (auto-deducts from Cash in Hand & adds to Other Payments) or **Bank** settlement.
- **Customers & Old Credit History**: 3-tab customer ledger (**Old Credit History** *[Full Access]*, **Credit Invoices**, **Payments** + Print History), `#OC-...` opening/old credit entries *(Full Access)*, and **Remove Customer** *(Full Access)* while preserving past bills.

### 4. Wi-Fi, Bluetooth & USB OTG Thermal Printing
- Supports **Wi-Fi TCP/IP (`9100`)**, **Classic Bluetooth SPP**, and **USB OTG ESC/POS** thermal printers (`58mm` / `384px` and `80mm` / `576px`).
- **Sinhala Unicode Bitmap Rasterizer (`GS v 0`)**: Crisp 1-bit monochrome receipts on any standard thermal printer.
- **Company Logo vs. B&W Thermal Header**: Color **Company Logo** is used for shared bills (PNG/PDF); B&W **Thermal Print Header Image** *(Full Access only)* is used exclusively for printing.
- **Interactive Test Print Preview**: Adjust **Print Contrast (`0%–100%`)** and **Bill Font Size (`80%–140%`)** live before printing; customize logo scale (`50% / 75% / 100%`), styled bilingual footers, and app branding footer (enabled by default, toggleable for Full Access).

### 5. Reports & Analytics *(Full Access)*
- **Daily Sales Report — Color-Coded Credit/Partial Status, Sold Items & Prices + Every Bill Printable (`v1.2.4`)**: In **Today's Sales Brief History**, Credit & Partial payee invoices highlight in **Red** if unpaid today and **Blue** if paid. Printing **Today's Sale** prints the itemized **Sold Items & Prices** breakdown alongside daily totals. Tap any bill, credit payment, return, or other payment row to open its full receipt Print/Share Preview (including Customer + Shop copies for Cheque bills). Separately tracks **Bank Sales**, **Cash Credit**, and **Cheque Credit** (with Cheque No).
- **Daily Commission**, **Vendor Statement** (brief history on tap), **Customer Outstanding**, and **Purchased Stock History** (`All Dates / Selected Date`).
- **Interactive Dashboard & Multi-Target Exit Backup (`v1.2.5`)**: Click any KPI tile for live history; customizable Quick Actions (direct **Other Payments** & **Settle Credit** popups); sortable Recent Bills (`5 / 10 / 20 / Today's Full Bills`); and **Exit Confirmation → Backup & Exit** opening a dedicated backup window with **Backup to Drive**, **Backup to Local**, and **Sync Firebase**.

### 6. Cloud Sync, Cross-Device Sync & Verified Backups
- **Offline JSON Backup & Ownership-Verified Restore** *(All Tiers)*: Portable with **Fruit Wholesale POS Windows** (`.exe` / `.jar`). Checks both **Phone Number** and **Firebase UID** on restore — restores **only when at least one matches** the signed-in account.
- **Google Firebase Online Sync** *(Full Access)*: Isolated per authenticated user under `pos_accounts/{uid}` with configurable bill-interval Auto-Sync (`1 / 3 / 5 / Custom`).
- **Cross-Device Sync** *(Full Access)*: Sync databases across Android & Windows devices signed into the same Google/Firebase account and phone number (`Main Device` support).
- **Google Drive Cloud Backup** *(Full Access)*: Saves backups inside a dedicated `Fruit Wholesale POS Backups` folder in the user's private Google Drive.

### 7. Security, Licensing & Admin Controls
- **Asymmetric ECDSA P-256 Offline Licensing (`FW3`)**: Verifies cryptographically signed `FW3-YYYYMMDD-...` keys offline using only the embedded public key (paired with **POS License**), automatic one-time **7-Day Free Trial** (`TRIAL-...`), and backward compatibility for legacy v1/v2 keys.
- **Admin-Authorized Clear Shop History** *(Full Access)*: Request clearing shop sales/stock/payment history from Settings — sends a notification to the **POS License** admin app (`Clear Alerts`) and executes only after one-time Admin approval.
- **Hardened App Lock**: 4-digit PIN stored as a **salted SHA-256 hash**, excluded from backups, with a **30-second lockout after 5 wrong attempts**.
- **Themes, Auto-Updater & Logs**: Custom theme colors, Dark & **AMOLED** themes *(Full Access)*, button shape radius, mandatory first-launch **User Agreement**, HTTPS-verified GitHub Releases in-app auto-updater (including `_patch_XX` support), and rolling **App Logs & Diagnostics**.

---

## 🔐 Free Tier vs. Full Access

| Feature | Free Tier | Full Access |
| :--- | :---: | :---: |
| Dashboard, Simple/Classic POS Billing, Non-Stock Bill & Returns | ✅ | ✅ |
| Vendors, Vendor/Purchased Stock-In & Customers | ✅ | ✅ |
| Wi-Fi, Bluetooth & USB Thermal Printing + Color Logo PNG/PDF Share | ✅ | ✅ |
| Offline JSON Backup (Phone/UID Verified), Notifications, Logs & Auto-Updater | ✅ | ✅ |
| Bank Payment Mode, Bank Details, Cheque Payments & Quick Payments | 🔒 | ✅ |
| Old Credit History, Additional Charges (Labor / Other Charge) & Remove Customer | 🔒 | ✅ |
| Thermal Print Header Image (B&W Print-Only) & Logo Size Scale | 🔒 | ✅ |
| Clear Shop Sale History (Admin-Authorized) | 🔒 | ✅ |
| Vendor Settlement, Split Bills & Settlement History | 🔒 | ✅ |
| Reports & PDF Analytics | 🔒 | ✅ |
| Themes (Dark / AMOLED / Colors / Button Shapes) | 🔒 | ✅ |
| Multiple Phone Numbers, Custom Receipt Footer & Branding Toggle | 🔒 | ✅ |
| Auto-Refresh, Salted PIN App Lock & Cloud Sync (Firebase / Drive / Cross-Device) | 🔒 | ✅ |

---

## ☁️ Cloud Setup & CI Secrets

1. **Firebase Console**:
   - Register package `com.fruitpos.fruit_wholesale_pos` with your keystore SHA-1 and enable **Google Sign-In**.
   - Publish [`firestore.rules`](firestore.rules) under **Firestore Database → Rules** (covers `pos_accounts`, `pos_licenses`, `pos_phone_sync`, and `pos_clear_requests`).
   - Enable **Google Drive API** in Google Cloud Console for Drive cloud backups.
2. **GitHub Actions Secrets** ([`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml)):
   - `ANDROID_DEBUG_KEYSTORE_B64` — Base64-encoded keystore for consistent APK signatures & SHA-1.
   - `GOOGLE_SERVICES_JSON_B64` — Base64-encoded `android/app/google-services.json` (kept out of Git via `.gitignore`).

---

## 🛠️ Build & Test

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

---

## 📄 License & Policy

- **License**: Proprietary — All Rights Reserved. See [`LICENSE`](LICENSE).
- **Changelog**: See [`CHANGELOG.md`](CHANGELOG.md).
- **Security**: See [`SECURITY.md`](SECURITY.md).
- **Author & Commercial Licensing**: Harshana (`Kadiya99`) — `+94 75 075 0651`
