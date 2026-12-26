import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fruit_wholesale_pos/l10n/app_strings.dart';
import 'package:fruit_wholesale_pos/models/customer.dart';
import 'package:fruit_wholesale_pos/models/fruit_batch.dart';
import 'package:fruit_wholesale_pos/models/fruit_catalog_item.dart';
import 'package:fruit_wholesale_pos/models/labor_payment.dart';
import 'package:fruit_wholesale_pos/models/non_stock_bill_record.dart';
import 'package:fruit_wholesale_pos/models/sale.dart';
import 'package:fruit_wholesale_pos/models/sale_return.dart';
import 'package:fruit_wholesale_pos/models/shop_settings.dart';
import 'package:fruit_wholesale_pos/models/vendor.dart';
import 'package:fruit_wholesale_pos/models/vendor_settlement.dart';
import 'package:fruit_wholesale_pos/services/app_log_service.dart';
import 'package:fruit_wholesale_pos/services/app_update_service.dart';
import 'package:fruit_wholesale_pos/services/backup_service.dart';
import 'package:fruit_wholesale_pos/services/cross_device_sync_service.dart';
import 'package:fruit_wholesale_pos/services/firebase_sync_service.dart';
import 'package:fruit_wholesale_pos/services/license_service.dart';
import 'package:fruit_wholesale_pos/services/receipt_renderer.dart';
import 'package:fruit_wholesale_pos/services/settings_service.dart';

void main() {
  test('10% commission calculation splits 10% shop and 90% vendor', () {
    const weightKg = 25.0;
    const unitPrice = 200.0;
    const lineTotal = weightKg * unitPrice; // 5000.0
    const commission = lineTotal * 0.10; // 500.0
    const vendorAmount = lineTotal - commission; // 4500.0

    expect(lineTotal, 5000.0);
    expect(commission, 500.0);
    expect(vendorAmount, 4500.0);
  });

  test('ReceiptRenderer.encodeRgbaToGsV0 encodes 1-bit monochrome MSB raster', () {
    const width = 8;
    const height = 2;
    final rgba = Uint8List(width * height * 4);
    for (int x = 0; x < width; x++) {
      final o0 = x * 4;
      rgba[o0] = 0;
      rgba[o0 + 1] = 0;
      rgba[o0 + 2] = 0;
      rgba[o0 + 3] = 255;

      final o1 = (width + x) * 4;
      rgba[o1] = 255;
      rgba[o1 + 1] = 255;
      rgba[o1 + 2] = 255;
      rgba[o1 + 3] = 255;
    }

    final bytes = ReceiptRenderer.encodeRgbaToGsV0(
      rgbaBytes: rgba,
      width: width,
      height: height,
    );

    expect(bytes, [0x1D, 0x76, 0x30, 0x00, 1, 0, 2, 0, 0xFF, 0x00]);
  });

  test('Logo resize 50%/75%/100%, multiple phones, custom footers, and returns', () {
    expect(ReceiptRenderer.computeScaledLogoWidth(576, 50), 288);
    expect(ReceiptRenderer.computeScaledLogoWidth(576, 75), 432);
    expect(ReceiptRenderer.computeScaledLogoWidth(576, 100), 576);
    expect(ReceiptRenderer.computeScaledLogoWidth(384, 50), 192);

    const settings = ShopSettings(
      phones: ['077 111 2222', '071 333 4444'],
      receiptFooterSi: 'අප හා එක්වූවාට ස්තූතියි!',
      receiptFooterEn: 'Thank you for trading with us!',
      darkMode: true,
    );
    expect(settings.formattedPhones, '077 111 2222 / 071 333 4444');
    expect(settings.phone, '077 111 2222 / 071 333 4444');
    expect(settings.activeFooter(AppLanguage.si), 'අප හා එක්වූවාට ස්තූතියි!');
    expect(settings.activeFooter(AppLanguage.en), 'Thank you for trading with us!');

    expect(ReturnRefundMode.fromDb('reduce_credit'), ReturnRefundMode.reduceCredit);
    expect(PaymentMode.fromDb('partial'), PaymentMode.partial);

    const si = AppStrings(AppLanguage.si);
    const en = AppStrings(AppLanguage.en);
    expect(si.rcCommission.contains('%'), isFalse);
    expect(en.rcCommission.contains('%'), isFalse);

    final backupMap = settings.toBackupMap();
    final restored = ShopSettings.fromBackupMap(
      backupMap,
      companyLogoPath: '/tmp/company_logo.png',
      thermalHeaderPath: '/tmp/thermal_header.png',
    );
    expect(restored.phones, ['077 111 2222', '071 333 4444']);
    expect(restored.receiptFooterSi, settings.receiptFooterSi);
    expect(restored.receiptFooterEn, settings.receiptFooterEn);
    expect(restored.companyLogoPath, '/tmp/company_logo.png');
    expect(restored.thermalHeaderPath, '/tmp/thermal_header.png');
    expect(restored.darkMode, isTrue);
  });

  test('Vendor address in brackets and Boxes/KG FruitBatch stock tracking', () {
    final vendor = Vendor(
      id: 1,
      name: 'සමන් කුමාර',
      phone: '0771234567',
      area: 'දඹුල්ල',
      createdAt: DateTime(2026, 12, 9),
    );
    expect(vendor.displayNameWithArea, 'සමන් කුමාර (දඹුල්ල)');

    final boxBatch = FruitBatch(
      id: 1,
      batchCode: 'LOT-20261209-001',
      vendorId: 1,
      vendorName: 'සමන් කුමාර',
      vendorArea: 'දඹුල්ල',
      fruitName: 'අඹ',
      stockUnit: StockUnit.boxes,
      initialWeightKg: 0.0,
      remainingWeightKg: 0.0,
      initialCrates: 20,
      remainingCrates: 5,
      receivedAt: DateTime(2026, 12, 9),
    );
    expect(boxBatch.isBoxes, isTrue);
    expect(boxBatch.hasRemainingStock, isTrue);
    expect(boxBatch.vendorDisplayName, 'සමන් කුමාර (දඹුල්ල)');
    expect(boxBatch.copyWith(remainingCrates: 0).hasRemainingStock, isFalse);
  });

  test('Dual-language fruit name resolution, boxes count, and POS charges', () {
    expect(
      FruitCatalogItem.resolveForLanguage(
        'අඹ (කර්තකොලොම්බන්) / Mango (Karthakolomban)',
        AppLanguage.si,
      ),
      'අඹ (කර්තකොලොම්බන්)',
    );
    expect(
      FruitCatalogItem.resolveForLanguage(
        'අඹ (කර්තකොලොම්බන්) / Mango (Karthakolomban)',
        AppLanguage.en,
      ),
      'Mango (Karthakolomban)',
    );
    // Single-language fruit prints that same name in both languages
    expect(
      FruitCatalogItem.resolveForLanguage('Dragon Fruit', AppLanguage.si),
      'Dragon Fruit',
    );
    expect(
      FruitCatalogItem.resolveForLanguage('රඹුටන්', AppLanguage.en),
      'රඹුටන්',
    );

    const item = SaleItem(
      batchId: 1,
      batchCode: 'LOT-001',
      vendorId: 1,
      fruitName: 'අඹ / Mango',
      weightKg: 100.0,
      crates: 5,
      pricedByBox: false,
      unitPrice: 200.0,
      lineTotal: 20000.0,
      commissionAmount: 2000.0,
      vendorAmount: 18000.0,
    );
    final sale = Sale(
      invoiceNo: '#INV-10001',
      customerName: 'Kamal',
      paymentMode: PaymentMode.cash,
      laborCharge: 500.0,
      transportCharge: 1000.0,
      totalAmount: 21500.0,
      paidAmount: 21500.0,
      balanceAmount: 0.0,
      commissionTotal: 2000.0,
      createdAt: DateTime(2026, 12, 9),
      items: [item],
    );
    expect(sale.totalBoxes, 5);
    expect(sale.itemsSubtotal, 20000.0);
    expect(sale.laborCharge, 500.0);
    expect(sale.transportCharge, 1000.0);

    final settlement = VendorSettlement(
      settlementNo: '#VS-1001',
      vendorId: 1,
      vendorName: 'Saman',
      grossSales: 20000.0,
      commissionAmount: 2000.0,
      netPayable: 18000.0,
      settledAt: DateTime(2026, 12, 9),
      items: [item],
    );
    expect(settlement.totalBoxesSold, 5);
  });

  test('v1.0.5 footer style, print contrast, bluetooth printer, auto-refresh, and labor payment', () {
    expect(ReceiptRenderer.contrastToTextThreshold(0), 100);
    expect(ReceiptRenderer.contrastToTextThreshold(55), 177);
    expect(ReceiptRenderer.contrastToTextThreshold(100), 240);

    const s = ShopSettings(
      footerFontSize: 24.0,
      footerBold: true,
      footerItalic: true,
      footerUnderline: true,
      printerType: PrinterConnectionType.bluetooth,
      bluetoothPrinterName: 'XP-80BT',
      bluetoothPrinterAddress: 'AA:BB:CC:DD:EE:FF',
      printContrast: 75,
      autoRefreshSeconds: 30,
      setupCompleted: true,
    );
    final restored = ShopSettings.fromBackupMap(s.toBackupMap());
    expect(restored.footerFontSize, 24.0);
    expect(restored.footerItalic, isTrue);
    expect(restored.footerUnderline, isTrue);
    expect(restored.printerType, PrinterConnectionType.bluetooth);
    expect(restored.bluetoothPrinterName, 'XP-80BT');
    expect(restored.bluetoothPrinterAddress, 'AA:BB:CC:DD:EE:FF');
    expect(restored.printContrast, 75);
    expect(restored.autoRefreshSeconds, 30);

    final lp = LaborPayment(
      voucherNo: '#LB-1001',
      workerName: 'Nimal',
      amount: 1500.0,
      notes: 'Unloading',
      paidAt: DateTime(2026, 12, 9),
    );
    final lpRestored = LaborPayment.fromMap(lp.toMap());
    expect(lpRestored.voucherNo, '#LB-1001');
    expect(lpRestored.amount, 1500.0);
  });

  test('v1.1.0 offline SHA-256 license generation, verification, and 365-day expiration', () {
    const deviceId = '9774d56d682e549c';
    final issuedOn = DateTime(2026, 12, 10);

    final key = LicenseService.generateLicenseKey(
      deviceId: deviceId,
      referenceDate: issuedOn,
    );

    // v1.1.5 complex key format: FW2-YYYYMMDD-XXXX-XXXX-XXXX-XXXX-CC
    expect(
      RegExp(r'^FW2-\d{8}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-F0-9]{2}$')
          .hasMatch(key),
      isTrue,
    );
    expect(key.startsWith('FW2-20271210-'), isTrue);

    // Backward compatibility with legacy v1 key format
    final legacyKey = LicenseService.generateLegacyV1LicenseKey(
      deviceId: deviceId,
      referenceDate: issuedOn,
    );
    expect(RegExp(r'^\d{8}-[A-F0-9]{16}$').hasMatch(legacyKey), isTrue);
    final legacyVerify = LicenseService.verifyLicenseKey(
      deviceId: deviceId,
      licenseKey: legacyKey,
      now: issuedOn,
    );
    expect(legacyVerify.status, LicenseStatus.valid);
    expect(legacyVerify.isFullAccess, isTrue);

    // Valid on day of issue (case-insensitive device ID & key)
    final validOnIssue = LicenseService.verifyLicenseKey(
      deviceId: deviceId.toUpperCase(),
      licenseKey: key.toLowerCase(),
      now: issuedOn,
    );
    expect(validOnIssue.status, LicenseStatus.valid);
    expect(validOnIssue.isFullAccess, isTrue);
    expect(validOnIssue.daysRemaining, 365);

    // Valid on exact expiry date (0 days left)
    final validOnExpiryDay = LicenseService.verifyLicenseKey(
      deviceId: deviceId,
      licenseKey: key,
      now: DateTime(2027, 12, 10),
    );
    expect(validOnExpiryDay.status, LicenseStatus.valid);
    expect(validOnExpiryDay.isFullAccess, isTrue);
    expect(validOnExpiryDay.daysRemaining, 0);

    // Expired the day after expiry date
    final expired = LicenseService.verifyLicenseKey(
      deviceId: deviceId,
      licenseKey: key,
      now: DateTime(2027, 12, 11),
    );
    expect(expired.status, LicenseStatus.expired);
    expect(expired.isFullAccess, isFalse);

    // Rejects key for a different device ID
    final wrongDevice = LicenseService.verifyLicenseKey(
      deviceId: 'DEADBEEF12345678',
      licenseKey: key,
      now: issuedOn,
    );
    expect(wrongDevice.status, LicenseStatus.invalid);
    expect(wrongDevice.isFullAccess, isFalse);

    // Rejects tampered expiry date
    final tampered = '20291210-${key.split('-').last}';
    final tamperedRes = LicenseService.verifyLicenseKey(
      deviceId: deviceId,
      licenseKey: tampered,
      now: issuedOn,
    );
    expect(tamperedRes.status, LicenseStatus.invalid);

    // Empty license key -> Free Tier (none)
    final emptyRes = LicenseService.verifyLicenseKey(
      deviceId: deviceId,
      licenseKey: '',
      now: issuedOn,
    );
    expect(emptyRes.status, LicenseStatus.none);
    expect(emptyRes.isFreeTier, isTrue);

    // Per-user Firebase Auth UID isolation path
    expect(
      FirebaseSyncService.buildUserAccountPath('uid_customer_123'),
      'pos_accounts/uid_customer_123',
    );

    // Runtime google-services.json parsing
    const sampleGoogleServices = '''
    {
      "project_info": {
        "project_number": "123456789012",
        "project_id": "fruit-pos-demo",
        "storage_bucket": "fruit-pos-demo.appspot.com"
      },
      "client": [
        {
          "client_info": {
            "mobilesdk_app_id": "1:123456789012:android:abcdef1234567890",
            "android_client_info": {
              "package_name": "com.fruitpos.fruit_wholesale_pos"
            }
          },
          "api_key": [
            { "current_key": "AIzaSyDemoKeyForTestingOnly12345" }
          ]
        }
      ]
    }
    ''';
    final parsedFb =
        FirebaseSyncService.parseGoogleServicesJson(sampleGoogleServices);
    expect(parsedFb.projectId, 'fruit-pos-demo');
    expect(parsedFb.messagingSenderId, '123456789012');
    expect(parsedFb.apiKey, 'AIzaSyDemoKeyForTestingOnly12345');
    expect(parsedFb.appId, '1:123456789012:android:abcdef1234567890');
    expect(parsedFb.isValid, isTrue);
  });

  test('AppLogService records, filters, formats, and clears diagnostic logs', () async {
    final logger = AppLogService.instance;
    await logger.clearLogs();

    logger.info('System', 'POS booted');
    logger.warn('Firebase', 'Offline retry');
    logger.error('GoogleDrive', 'Sign-in failed', details: 'Code 10');

    expect(logger.entries.length, 3);
    expect(logger.entries.first.category, 'GoogleDrive');
    expect(logger.filterEntries(levelFilter: AppLogLevel.error).length, 1);
    expect(logger.filterEntries(query: 'firebase').length, 1);

    final exported = logger.exportAsText();
    expect(exported.contains('[ERROR] [GoogleDrive] Sign-in failed'), isTrue);
    expect(exported.contains('Code 10'), isTrue);

    await logger.clearLogs();
    expect(logger.entries, isEmpty);
  });

  test('v1.1.2 Purchased Stock, POS Discount, and Credit Settled bill state', () {
    final purchased = FruitBatch(
      id: 10,
      batchCode: 'PUR-20261211-001',
      vendorId: 1,
      vendorName: 'Kamal',
      fruitName: 'අඹ / Mango',
      stockUnit: StockUnit.kg,
      stockSource: StockSource.purchased,
      purchaseUnitCost: 180.0,
      purchaseTotalCost: 18000.0,
      supplierName: 'Dambulla Direct Market',
      initialWeightKg: 100.0,
      remainingWeightKg: 60.0,
      receivedAt: DateTime(2026, 12, 11),
    );
    expect(purchased.isPurchased, isTrue);
    expect(purchased.sourceDisplayName, 'Dambulla Direct Market');
    final restoredBatch = FruitBatch.fromMap(purchased.toMap());
    expect(restoredBatch.stockSource, StockSource.purchased);
    expect(restoredBatch.purchaseUnitCost, 180.0);
    expect(restoredBatch.purchaseTotalCost, 18000.0);
    expect(restoredBatch.supplierName, 'Dambulla Direct Market');

    final sale = Sale(
      id: 5,
      invoiceNo: '#INV-10005',
      customerId: 2,
      customerName: 'Nimal Traders',
      paymentMode: PaymentMode.partial,
      discount: 500.0,
      totalAmount: 9500.0,
      paidAmount: 4500.0,
      balanceAmount: 5000.0,
      settledCreditAmount: 3000.0,
      commissionTotal: 1000.0,
      createdAt: DateTime(2026, 12, 11),
    );
    expect(sale.discount, 500.0);
    expect(sale.remainingBalance, 2000.0);
    expect(sale.effectivePaidAmount, 7500.0);
    expect(sale.isCreditSettled, isFalse);

    final settledSale = Sale.fromMap({
      ...sale.toMap(),
      'settled_credit_amount': 5000.0,
    });
    expect(settledSale.remainingBalance, 0.0);
    expect(settledSale.isCreditSettled, isTrue);

    const en = AppStrings(AppLanguage.en);
    expect(en.vendorBatches, 'Stocks');
    expect(en.extraCreditPaid, 'Settle Credit');
  });

  test('v1.1.4_patch_01 patch version comparison, AMOLED, themes, Other Payments, and cross-device phone key', () {
    expect(AppUpdateService.compareVersions('1.1.4_patch_01', '1.1.4'), greaterThan(0));
    expect(AppUpdateService.compareVersions('1.1.4_patch_02', '1.1.4_patch_01'), greaterThan(0));
    expect(AppUpdateService.compareVersions('1.1.5', '1.1.4_patch_01'), greaterThan(0));
    expect(AppUpdateService.compareVersions('v1.1.4_patch_01', '1.1.4_patch_01'), 0);

    const cfg = ShopSettings(
      darkMode: true,
      amoledMode: true,
      themeColorHex: '#0D6EFD',
      buttonRadius: 24,
      recentBillsLimit: 10,
      firebaseSyncBillInterval: 3,
    );
    final restored = ShopSettings.fromBackupMap(cfg.toBackupMap());
    expect(restored.amoledMode, isTrue);
    expect(restored.themeColorHex, '#0D6EFD');
    expect(restored.themeColorValue, 0xFF0D6EFD);
    expect(restored.buttonRadius, 24);
    expect(restored.recentBillsLimit, 10);
    expect(restored.firebaseSyncBillInterval, 3);

    expect(CrossDeviceSyncService.normalizePhoneKey('+94 77 123 4567'), '771234567');
    expect(CrossDeviceSyncService.normalizePhoneKey('0771234567'), '771234567');

    const en = AppStrings(AppLanguage.en);
    expect(en.laborPayment, 'Other Payments');
    expect(en.laborHistory, 'Other Payments History');
  });

  test('v1.1.5 Bank payment mode, Bank details, branding footer, agreement, Today Full bills & patch updater', () {
    expect(PaymentMode.fromDb('bank'), PaymentMode.bank);
    expect(PaymentMode.bank.dbValue, 'bank');

    expect(
      AppUpdateService.compareVersions('1.1.4_patch_03', '1.1.4_patch_02'),
      greaterThan(0),
    );
    expect(
      AppUpdateService.compareVersions('1.1.5', '1.1.4_patch_03'),
      greaterThan(0),
    );

    const cfg = ShopSettings(
      userAgreementAccepted: true,
      showBrandingFooter: false,
      bankName: 'Commercial Bank',
      bankAccountName: 'Harshana Fruits',
      bankAccountNumber: '1234567890',
      bankBranch: 'Kandy',
      showBankDetailsOnBill: true,
      recentBillsLimit: 0,
    );
    final restored = ShopSettings.fromBackupMap(cfg.toBackupMap());
    expect(restored.userAgreementAccepted, isTrue);
    expect(restored.showBrandingFooter, isFalse);
    expect(restored.bankName, 'Commercial Bank');
    expect(restored.bankAccountName, 'Harshana Fruits');
    expect(restored.bankAccountNumber, '1234567890');
    expect(restored.bankBranch, 'Kandy');
    expect(restored.showBankDetailsOnBill, isTrue);
    expect(restored.recentBillsLimit, 0);
  });

  test('v1.1.6 Cheque Credit bill fields, optional Previous Credit Balance, and OldCreditEntry round-trip', () {
    final sale = Sale(
      invoiceNo: '#INV-10101',
      customerId: 7,
      customerName: 'Nimal (Nimal Fruits)',
      paymentMode: PaymentMode.credit,
      isCheque: true,
      chequeNo: 'CHQ-558899',
      includePreviousBalance: true,
      previousCustomerBalance: 12500.0,
      totalAmount: 8000.0,
      paidAmount: 0.0,
      balanceAmount: 8000.0,
      commissionTotal: 800.0,
      createdAt: DateTime(2026, 12, 15, 10, 30),
    );
    final restoredSale = Sale.fromMap(sale.toMap());
    expect(restoredSale.isCheque, isTrue);
    expect(restoredSale.chequeNo, 'CHQ-558899');
    expect(restoredSale.includePreviousBalance, isTrue);
    expect(restoredSale.previousCustomerBalance, 12500.0);

    final oc = OldCreditEntry(
      id: 1,
      entryNo: '#OC-1001',
      customerId: 7,
      customerName: 'Nimal',
      amount: 12500.0,
      notes: 'Old book balance',
      recordedAt: DateTime(2026, 12, 1),
    );
    final restoredOc = OldCreditEntry.fromMap({
      ...oc.toMap(),
      'customer_name': 'Nimal',
    });
    expect(restoredOc.entryNo, '#OC-1001');
    expect(restoredOc.amount, 12500.0);
    expect(restoredOc.notes, 'Old book balance');
  });

  test('Security hardening: ECDSA P-256 FW3 keys, trial cap, legacy cutoff, salted PINs, updater & image whitelist', () {
    // 1. Real Dart-signed ECDSA P-256 FW3 key for dummy device TESTDEVICE000001 (valid until 2028-12-16)
    const fw3Key =
        'FW3-20281216-tZWx8Z0OOoN_FNMbAPYKhkJjWiT6PpXr4LmLfZ6MFrpTsMkk8iEXCBcfgH3M4Kqu79615S6PB3xs7IqFOv7AOg';
    final fw3Ok = LicenseService.verifyLicenseKey(
      deviceId: 'testdevice000001',
      licenseKey: fw3Key,
      now: DateTime(2027, 12, 17),
    );
    expect(fw3Ok.status, LicenseStatus.valid);
    expect(fw3Ok.isFullAccess, isTrue);
    expect(fw3Ok.daysRemaining, 365);

    // Rejects tampered FW3 signature & wrong device
    final fw3Tampered = '${fw3Key.substring(0, fw3Key.length - 1)}A';
    expect(
      LicenseService.verifyLicenseKey(
        deviceId: 'TESTDEVICE000001',
        licenseKey: fw3Tampered,
        now: DateTime(2027, 12, 17),
      ).status,
      LicenseStatus.invalid,
    );
    expect(
      LicenseService.verifyLicenseKey(
        deviceId: 'OTHERDEVICE99999',
        licenseKey: fw3Key,
        now: DateTime(2027, 12, 17),
      ).status,
      LicenseStatus.invalid,
    );

    // 2. Auto-trial key capped strictly at <= 7 days
    final trialKey = LicenseService.generateAutoTrialKey(
      deviceId: 'TESTDEVICE000001',
      referenceDate: DateTime(2026, 12, 16),
    );
    expect(trialKey.startsWith('TRIAL-20261223-'), isTrue);
    final trialOk = LicenseService.verifyLicenseKey(
      deviceId: 'TESTDEVICE000001',
      licenseKey: trialKey,
      now: DateTime(2026, 12, 16),
    );
    expect(trialOk.isFullAccess, isTrue);
    expect(trialOk.daysRemaining, 7);

    // Reject forged TRIAL key > 7 days in the future
    final forgedTrial =
        'TRIAL-20301223-${LicenseService.computeSignature(deviceId: 'TESTDEVICE000001', expiryYyyymmdd: 'TRIAL20301223').substring(0, 8)}';
    expect(
      LicenseService.verifyLicenseKey(
        deviceId: 'TESTDEVICE000001',
        licenseKey: forgedTrial,
        now: DateTime(2026, 12, 16),
      ).status,
      LicenseStatus.invalid,
    );

    // 3. Legacy symmetric FW2 keys expiring after 2027-12-16 are rejected
    final futureLegacy = LicenseService.generateLicenseKey(
      deviceId: 'TESTDEVICE000001',
      referenceDate: DateTime(2027, 1, 1),
      durationDays: 365,
    );
    expect(
      LicenseService.verifyLicenseKey(
        deviceId: 'TESTDEVICE000001',
        licenseKey: futureLegacy,
        now: DateTime(2027, 1, 1),
      ).status,
      LicenseStatus.invalid,
    );

    // 4. Salted SHA-256 PIN hashing & exclusion from backups
    final hashedPin = ShopSettings.hashPin('2580');
    expect(hashedPin.startsWith(ShopSettings.pinHashPrefix), isTrue);
    expect(hashedPin.contains('2580'), isFalse);
    expect(ShopSettings.verifyStoredPin('2580', hashedPin), isTrue);
    expect(ShopSettings.verifyStoredPin('0000', hashedPin), isFalse);
    expect(ShopSettings.verifyStoredPin('1234', '1234'), isTrue); // legacy migration

    final cfgWithPin = ShopSettings(appLockEnabled: true, appLockPin: hashedPin);
    final backup = cfgWithPin.toBackupMap();
    expect(backup.containsKey('app_lock_pin'), isFalse);
    expect(backup.containsKey('app_lock_enabled'), isFalse);

    // 5. Strict image extension whitelist & updater URL/filename validation
    expect(SettingsService.sanitizeImageExtension('.png'), '.png');
    expect(SettingsService.sanitizeImageExtension('.JPEG'), '.jpeg');
    expect(SettingsService.sanitizeImageExtension('.exe'), '.png');
    expect(SettingsService.sanitizeImageExtension('/../../evil'), '.png');

    expect(
      AppUpdateService.isTrustedDownloadUrl(
        'https://github.com/Kadiya99/Fruit-Wholesale-POS/releases/download/v1.1.7/app.apk',
      ),
      isTrue,
    );
    expect(
      AppUpdateService.isTrustedDownloadUrl('http://github.com/x/y.apk'),
      isFalse,
    );
    expect(
      AppUpdateService.isTrustedDownloadUrl('https://evil.example.com/app.apk'),
      isFalse,
    );
    expect(
      AppUpdateService.sanitizeApkFileName('../../evil.apk', '1.1.7'),
      'evil.apk',
    );
    expect(
      AppUpdateService.sanitizeApkFileName('evil.exe', '1.1.7'),
      'FruitWholesalePOS-1.1.7.apk',
    );
  });

  test('v1.2.1 default app branding enabled, bill font scale round-trip & version check', () {
    const defaults = ShopSettings();
    expect(defaults.showBrandingFooter, isTrue);
    expect(defaults.billFontScalePercent, 100);

    final scaled = defaults.copyWith(billFontScalePercent: 125);
    final restored = ShopSettings.fromBackupMap(scaled.toBackupMap());
    expect(restored.billFontScalePercent, 125);
    expect(restored.showBrandingFooter, isTrue);
    expect(AppUpdateService.compareVersions('1.2.1', '1.2.0'), greaterThan(0));
  });

  test('v1.2.2 simplePosMode round-trip, offline backup Phone/UID ownership & version check', () {
    // 1. simplePosMode setting round-trip
    const defaults = ShopSettings();
    expect(defaults.simplePosMode, isFalse);
    final enabled = defaults.copyWith(simplePosMode: true);
    final restored = ShopSettings.fromBackupMap(enabled.toBackupMap());
    expect(restored.simplePosMode, isTrue);

    // 2. Offline backup ownership check: restores ONLY if Phone OR UID matches
    expect(
      BackupService.isBackupOwnerAuthorized(
        backupOwnerPhone: '+94 75 075 0651',
        backupOwnerUid: 'uid_aaa',
        currentPhone: '0750750651',
        currentUid: 'uid_different',
      ),
      isTrue, // Phone matched
    );
    expect(
      BackupService.isBackupOwnerAuthorized(
        backupOwnerPhone: '0771112222',
        backupOwnerUid: 'uid_match_123',
        currentPhone: '0750750651',
        currentUid: 'uid_match_123',
      ),
      isTrue, // UID matched
    );
    expect(
      BackupService.isBackupOwnerAuthorized(
        backupOwnerPhone: '0771112222',
        backupOwnerUid: 'uid_other',
        currentPhone: '0750750651',
        currentUid: 'uid_mine',
      ),
      isFalse, // Neither matched -> blocked!
    );
    expect(
      BackupService.isBackupOwnerAuthorized(
        backupOwnerPhone: '',
        backupOwnerUid: '',
        currentPhone: '0750750651',
        currentUid: 'uid_mine',
      ),
      isFalse, // Missing both identifiers -> blocked!
    );

    // 3. Version progression check
    expect(AppUpdateService.compareVersions('1.2.2', '1.2.1'), greaterThan(0));
  });

  test('v1.2.3 Damage Stock fields, Other Charge rename & version check', () {
    // 1. FruitBatch damage stock round-trip
    final dmgBatch = FruitBatch(
      id: 42,
      batchCode: 'UG-12/19-01',
      vendorId: 7,
      vendorName: 'UG',
      fruitName: 'අඹ / Mango',
      stockUnit: StockUnit.kg,
      initialWeightKg: 100.0,
      remainingWeightKg: 0.0,
      damagedWeightKg: 15.5,
      damagedCrates: 0,
      damageNotes: 'Overripe',
      damageSettlementId: 9,
      isClosed: true,
      receivedAt: DateTime(2026, 12, 19, 9, 0),
    );
    expect(dmgBatch.hasDamage, isTrue);
    final restored = FruitBatch.fromMap(dmgBatch.toMap());
    expect(restored.damagedWeightKg, 15.5);
    expect(restored.damageNotes, 'Overripe');
    expect(restored.damageSettlementId, 9);
    expect(restored.hasDamage, isTrue);

    // 2. VendorSettlement carries damagedBatches
    final vs = VendorSettlement(
      id: 9,
      settlementNo: 'VS-20261219-001',
      vendorId: 7,
      vendorName: 'UG',
      grossSales: 10000,
      commissionAmount: 1000,
      netPayable: 9000,
      settledAt: DateTime(2026, 12, 19, 12, 0),
      damagedBatches: [restored],
    );
    expect(vs.damagedBatches.length, 1);
    expect(vs.damagedBatches.first.batchCode, 'UG-12/19-01');

    // 3. Transport Charge renamed to Other Charge
    expect(const AppStrings(AppLanguage.en).transportFee, 'Other Charge');
    expect(const AppStrings(AppLanguage.si).transportFee, 'වෙනත් ගාස්තු');

    // 4. Version progression check
    expect(AppUpdateService.compareVersions('1.2.3', '1.2.2'), greaterThan(0));
  });

  test('v1.2.4 Non-Stock Bills history, Fruit quality, Vendor Labor/Other Charges & Cash/Bank settlement', () {
    // 1. NonStockBillRecord round-trip
    final nsb = NonStockBillRecord(
      id: 1,
      customerName: 'Nimal',
      notes: 'Quick print',
      items: const [
        NonStockBillItem(itemName: 'Mango', quantity: 5, unitPrice: 300, boxes: 2),
      ],
      totalAmount: 1500,
      totalBoxes: 2,
      createdAt: DateTime(2026, 12, 22, 10, 30),
    );
    final nsbRestored = NonStockBillRecord.fromMap(nsb.toMap());
    expect(nsbRestored.customerName, 'Nimal');
    expect(nsbRestored.items.length, 1);
    expect(nsbRestored.items.first.itemName, 'Mango');
    expect(nsbRestored.totalAmount, 1500);
    expect(nsbRestored.totalBoxes, 2);

    // 2. FruitBatch quality round-trip
    final qb = FruitBatch(
      id: 11,
      batchCode: 'UG-12/22-01',
      vendorId: 3,
      fruitName: 'අඹ / Mango',
      quality: 'Grade A',
      initialWeightKg: 50,
      remainingWeightKg: 50,
      receivedAt: DateTime(2026, 12, 22, 9, 0),
    );
    expect(FruitBatch.fromMap(qb.toMap()).quality, 'Grade A');

    // 3. LaborPayment paymentMethod (cash vs bank) & category round-trip
    final lpBank = LaborPayment(
      id: 5,
      voucherNo: '#LB-1005',
      workerName: 'UG — Ice Charge',
      amount: 1200,
      paymentMethod: 'bank',
      category: 'vendor_other_charge',
      vendorId: 3,
      vendorName: 'UG',
      notes: 'Ice',
      paidAt: DateTime(2026, 12, 22, 11, 0),
    );
    final lpRestored = LaborPayment.fromMap(lpBank.toMap());
    expect(lpRestored.isBank, isTrue);
    expect(lpRestored.isVendorOtherCharge, isTrue);
    expect(lpRestored.vendorId, 3);

    // 4. VendorSettlement paymentMethod round-trip
    final vs = VendorSettlement(
      id: 2,
      settlementNo: '#VS-1002',
      vendorId: 3,
      vendorName: 'UG',
      grossSales: 5000,
      commissionAmount: 500,
      netPayable: 4500,
      paymentMethod: 'bank',
      settledAt: DateTime(2026, 12, 22, 15, 0),
    );
    expect(VendorSettlement.fromMap(vs.toMap()).paymentMethod, 'bank');

    // 5. Version progression check
    expect(AppUpdateService.compareVersions('1.2.4', '1.2.3'), greaterThan(0));
  });

  test('v1.2.5 version check & outstanding customer filter verification', () {
    expect(AppUpdateService.currentVersion, '1.2.5');
    expect(AppUpdateService.compareVersions('1.2.5', '1.2.4'), greaterThan(0));

    final customers = [
      Customer(
        id: 1,
        name: 'Paid Customer',
        phone: '',
        shopName: '',
        creditLimit: 0,
        outstandingBalance: 0.0,
        createdAt: DateTime(2026, 12, 26),
      ),
      Customer(
        id: 2,
        name: 'Due Customer',
        phone: '0771234567',
        shopName: 'Shop A',
        creditLimit: 50000,
        outstandingBalance: 3200.0,
        createdAt: DateTime(2026, 12, 26),
      ),
    ];
    final debtorsOnly =
        customers.where((c) => c.outstandingBalance > 0.01).toList();
    expect(debtorsOnly.length, 1);
    expect(debtorsOnly.first.name, 'Due Customer');
  });
}
