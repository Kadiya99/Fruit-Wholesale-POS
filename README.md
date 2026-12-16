# 🥭 Fruit Wholesale POS — Android (`v1.2.1`)

![Version](https://img.shields.io/badge/version-1.2.1-1B7F4B)
![Platform](https://img.shields.io/badge/platform-Android-3DDC84)
![Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B)
![Languages](https://img.shields.io/badge/UI-%E0%B7%83%E0%B7%92%E0%B6%82%E0%B7%84%E0%B6%BD%20%7C%20English-orange)

An offline-first Android Point-of-Sale (POS) application built for Sri Lankan wholesale fruit markets (such as Dambulla Dedicated Economic Centre). Designed around the **10% commission wholesale model**, with full **Sinhala & English** UI, **Wi-Fi, Bluetooth & USB OTG ESC/POS thermal receipt printing**, **per-customer isolated Firebase Cloud Sync, Cross-Device Sync & Google Drive Backup**, and **offline-verifiable ECDSA P-256 licensing**.

---

## ✨ Key Features

### 1. POS Billing & Commission Engine
- **2-Step Tile Stock Selection**: Fast **Vendor Tiles → Fruit Type Tiles** batch selection — automatically selects the stock batch immediately when a vendor has only one active stock type.
- **KG & Boxes/Crates Billing**: Sell by KG or Boxes (price per Box or per KG) with live stock deduction, oversell prevention, and automatic **10% commission / 90% vendor payable** split.
- **Flexible Payment Modes**:
  - **Cash**, **Bank** *(Full Access, with optional printable Bank Details)*, **Credit**, and **Partial Payment**.
  - **Cheque Credit Billing**: Prints **2 copies** — **Customer Copy** + **Shop Copy** (with a dedicated **Customer Signature** space between the bill end and receipt footer).
  - **Optional Previous Credit Balance on Bill**: Show customer's prior outstanding balance and new total due on printed bills without double-counting.
  - **Same-Day Credit Settlement Rule**: Credits settled the same day automatically shift from Credit Given to Cash Sales without double-counting Cash in Hand.
- **Smart Customer Picker**: Instant searchable customer list, **+ Add New Customer** (**Temporary** for this bill only or **Permanent** saved to DB), Walk-in Customer support, and credit limit warnings.
- **Non-Stock Quick Bill**: Print ad-hoc item bills (editable Item Name, Qty, Price, Box Count) with **no invoice number** and zero impact on stock or sales records.
- **Bill Sharing (2 Methods)**: Share completed bills and receipts as **PNG** or **PDF** right from the receipt preview dialog.
- **Other Payments, Settle Credit & Item Returns**: Inline Other Payments (with Today/All History), Settle Credit, Discount (Rs.), Additional Charges *(Full Access)*, and KG/Box Returns (auto-removes returned bills from Recent Bills and nets out Vendor Settlements).

### 2. Vendors, Stocks & Customers
- **Simplified Vendor List & Smart Batch IDs**: Click-to-view vendor profiles, quick **+ Add Vendor** and **+ Add Fruit Type** inside Stock In, and automatic `VendorName-MM/DD-NN` batch IDs for both **Vendor Stock** (consignment commission) and **Purchased Stock** (`PUR-...`, 0% commission).
- **Split & Editable Vendor Settlements** *(Full Access)*: Settle all unsettled stock, split by stock date, or select custom items with checkboxes; edit stock price, commission, or quantity before settling.
- **Customers & Old Credit History**: Full 3-tab customer ledger (**Old Credit History**, **Credit Invoices**, **Payments** + Print History), `#OC-...` opening/old credit entries, and **Remove Customer** *(Full Access)* while preserving past bills.

### 3. Wi-Fi, Bluetooth & USB OTG Thermal Printing
- Supports **Wi-Fi TCP/IP (`9100`)**, **Classic Bluetooth SPP**, and **USB OTG ESC/POS** thermal printers (`58mm` / `384px` and `80mm` / `576px`).
- **Sinhala Unicode Bitmap Rasterizer (`GS v 0`)**: Crisp 1-bit monochrome receipts on any standard thermal printer.
- **Interactive Test Print Preview**: Adjust **Print Contrast (`0%–100%`)** and **Bill Font Size (`80%–140%`)** live before printing; customize Shop Logo, Thermal Header Image (`50% / 75% / 100%`), styled bilingual footers, and app branding footer (enabled by default, toggleable for Full Access).

### 4. Reports & Analytics *(Full Access)*
- **Daily Sales Report**: Clickable brief histories with thermal printing and PDF export — includes **Bank Sales** and splits **Credit Given** separately into **Cash Credit** and **Cheque Credit** histories (with Cheque No).
- **Daily Commission**, **Vendor Statement** (brief history on tap), **Customer Outstanding**, and **Purchased Stock History** (`All Dates / Selected Date`).
- **Interactive Dashboard**: Click any KPI tile for live history; customizable Quick Actions; sortable Recent Bills (`5 / 10 / 20 / Today's Full Bills`).

### 5. Cloud Sync, Cross-Device Sync & Backups
- **Offline JSON Backup & Restore** *(All Tiers)*: Portable with **Fruit Wholesale POS Windows** (`.exe` / `.jar`).
- **Google Firebase Online Sync** *(Full Access)*: Isolated per authenticated user under `pos_accounts/{uid}` with configurable bill-interval Auto-Sync (`1 / 3 / 5 / Custom`).
- **Cross-Device Sync** *(Full Access)*: Sync databases across Android & Windows devices signed into the same Google/Firebase account and phone number (`Main Device` support).
- **Google Drive Cloud Backup** *(Full Access)*: Saves backups inside a dedicated `Fruit Wholesale POS Backups` folder in the user's private Google Drive.

### 6. Security, Licensing & Admin Controls
- **Asymmetric ECDSA P-256 Offline Licensing (`FW3`)**: Verifies cryptographically signed `FW3-YYYYMMDD-...` keys offline using only the embedded public key (paired with **POS License v1.2.1**), automatic one-time **7-Day Free Trial** (`TRIAL-...`), and backward compatibility for legacy v1/v2 keys.
- **Admin-Authorized Clear Shop History**: Request clearing shop sales/stock/payment history from Settings — sends a notification to the **POS License** admin app (`Clear Alerts`) and executes only after one-time Admin approval.
- **Hardened App Lock**: 4-digit PIN stored as a **salted SHA-256 hash**, excluded from backups, with a **30-second lockout after 5 wrong attempts**.
- **Themes, Auto-Updater & Logs**: Custom theme colors, Dark & **AMOLED** themes *(Full Access)*, button shape radius, mandatory first-launch **User Agreement**, HTTPS-verified GitHub Releases in-app auto-updater (including `_patch_XX` support), and rolling **App Logs & Diagnostics**.

---

## 🔐 Free Tier vs. Full Access

| Feature | Free Tier | Full Access |
| :--- | :---: | :---: |
| Dashboard, Core POS Billing, Non-Stock Bill & Returns | ✅ | ✅ |
| Vendors, Vendor/Purchased Stock-In & Customers | ✅ | ✅ |
| Wi-Fi, Bluetooth & USB Thermal Printing + PNG/PDF Share | ✅ | ✅ |
| Offline JSON Backup, App Logs & Auto-Updater | ✅ | ✅ |
| Bank Payment Mode, Bank Details & Quick Payments | 🔒 | ✅ |
| Additional Charges (Labor / Transport) & Remove Customer | 🔒 | ✅ |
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

See [`CHANGELOG.md`](CHANGELOG.md) for full release history and [`SECURITY.md`](SECURITY.md) for our security policy.
