import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/shop_settings.dart';

class SettingsService {
  static const _kShopNameSi = 'shop_name_si';
  static const _kShopNameEn = 'shop_name_en';
  static const _kAddress = 'shop_address';
  static const _kLegacyPhone = 'shop_phone';
  static const _kPhones = 'shop_phones';
  static const _kCommission = 'commission_percent';
  static const _kCompanyLogo = 'company_logo_path';
  static const _kThermalHeader = 'thermal_header_path';
  static const _kThermalLogoScale = 'thermal_logo_scale';
  static const _kShowShopDetailsOnBill = 'show_shop_details_on_bill';
  static const _kFooterSi = 'receipt_footer_si';
  static const _kFooterEn = 'receipt_footer_en';
  static const _kFooterFontSize = 'footer_font_size';
  static const _kFooterBold = 'footer_bold';
  static const _kFooterItalic = 'footer_italic';
  static const _kFooterUnderline = 'footer_underline';
  static const _kPrinterType = 'printer_type';
  static const _kPrinterIp = 'printer_ip';
  static const _kPrinterPort = 'printer_port';
  static const _kBtName = 'bluetooth_printer_name';
  static const _kBtAddress = 'bluetooth_printer_address';
  static const _kUsbName = 'usb_printer_name';
  static const _kUsbVendorId = 'usb_vendor_id';
  static const _kUsbProductId = 'usb_product_id';
  static const _kPaperWidth = 'paper_width_mm';
  static const _kPrintContrast = 'print_contrast';
  static const _kBillFontScalePercent = 'bill_font_scale_percent';
  static const _kLanguage = 'app_language';
  static const _kAppLockEnabled = 'app_lock_enabled';
  static const _kAppLockPin = 'app_lock_pin';
  static const _kLockOnBackground = 'lock_on_background';
  static const _kDarkMode = 'dark_mode';
  static const _kAmoledMode = 'amoled_mode';
  static const _kThemeColorHex = 'theme_color_hex';
  static const _kButtonRadius = 'button_radius';
  static const _kRecentBillsLimit = 'recent_bills_limit';
  static const _kFirebaseSyncBillInterval = 'firebase_sync_bill_interval';
  static const _kCrossDeviceSync = 'cross_device_sync_enabled';
  static const _kIsMainDevice = 'is_main_device';
  static const _kLastCrossDeviceSyncAt = 'last_cross_device_sync_at';
  static const _kQuickActions = 'quick_actions';
  static const _kUserAgreementAccepted = 'user_agreement_accepted';
  static const _kShowBrandingFooter = 'show_branding_footer';
  static const _kBankName = 'bank_name';
  static const _kBankAccountName = 'bank_account_name';
  static const _kBankAccountNumber = 'bank_account_number';
  static const _kBankBranch = 'bank_branch';
  static const _kShowBankDetailsOnBill = 'show_bank_details_on_bill';
  static const _kAutoRefreshSeconds = 'auto_refresh_seconds';
  static const _kSetupCompleted = 'setup_completed';
  static const _kSignedInPhone = 'signed_in_phone';
  static const _kPhoneSignInCompleted = 'phone_sign_in_completed';
  static const _kLicenseKey = 'license_key';
  static const _kFirebaseAutoSync = 'firebase_auto_sync_enabled';
  static const _kLastFirebaseSyncAt = 'last_firebase_sync_at';
  static const _kLastDriveBackupAt = 'last_google_drive_backup_at';
  static const _kSimplePosMode = 'simple_pos_mode';

  Future<ShopSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final logoPath = prefs.getString(_kCompanyLogo);
    final headerPath = prefs.getString(_kThermalHeader);

    List<String> phones = prefs.getStringList(_kPhones) ?? [];
    if (phones.isEmpty) {
      final legacy = prefs.getString(_kLegacyPhone);
      if (legacy != null && legacy.trim().isNotEmpty) {
        phones = [legacy.trim()];
      } else {
        phones = ['077 123 4567'];
      }
    }

    final rawScale = prefs.getInt(_kThermalLogoScale) ?? 100;
    final logoScale =
        (rawScale == 50 || rawScale == 75 || rawScale == 100) ? rawScale : 100;

    // On brand-new installs (no saved shop name yet), show the Pre-Setup wizard.
    // On upgrades from earlier versions that already saved settings, treat setup as completed.
    final bool setupCompleted =
        prefs.getBool(_kSetupCompleted) ?? prefs.containsKey(_kShopNameSi);

    return ShopSettings(
      shopNameSi: prefs.getString(_kShopNameSi) ?? 'ලංකා පළතුරු හෝල්සේල්',
      shopNameEn: prefs.getString(_kShopNameEn) ?? 'Lanka Fruit Wholesale',
      address: prefs.getString(_kAddress) ?? 'Dambulla Dedicated Economic Centre',
      phones: phones,
      commissionPercent: prefs.getDouble(_kCommission) ?? 10.0,
      companyLogoPath:
          logoPath != null && File(logoPath).existsSync() ? logoPath : null,
      thermalHeaderPath:
          headerPath != null && File(headerPath).existsSync() ? headerPath : null,
      thermalLogoScale: logoScale,
      showShopDetailsOnBill: prefs.getBool(_kShowShopDetailsOnBill) ?? true,
      receiptFooterSi:
          prefs.getString(_kFooterSi) ?? 'ස්තූතියි! නැවත එන්න.',
      receiptFooterEn:
          prefs.getString(_kFooterEn) ?? 'Thank you! Come again.',
      footerFontSize:
          (prefs.getDouble(_kFooterFontSize) ?? 20.0).clamp(12.0, 30.0),
      footerBold: prefs.getBool(_kFooterBold) ?? true,
      footerItalic: prefs.getBool(_kFooterItalic) ?? false,
      footerUnderline: prefs.getBool(_kFooterUnderline) ?? false,
      printerType:
          PrinterConnectionType.fromDb(prefs.getString(_kPrinterType)),
      printerIp: prefs.getString(_kPrinterIp) ?? '192.168.1.100',
      printerPort: prefs.getInt(_kPrinterPort) ?? 9100,
      bluetoothPrinterName: prefs.getString(_kBtName) ?? '',
      bluetoothPrinterAddress: prefs.getString(_kBtAddress) ?? '',
      usbPrinterName: prefs.getString(_kUsbName) ?? '',
      usbVendorId: prefs.getInt(_kUsbVendorId) ?? 0,
      usbProductId: prefs.getInt(_kUsbProductId) ?? 0,
      paperWidth: PaperWidth.fromMm(prefs.getInt(_kPaperWidth) ?? 80),
      printContrast: (prefs.getInt(_kPrintContrast) ?? 55).clamp(0, 100),
      billFontScalePercent:
          (prefs.getInt(_kBillFontScalePercent) ?? 100).clamp(80, 140),
      language: (prefs.getString(_kLanguage) ?? 'si') == 'en'
          ? AppLanguage.en
          : AppLanguage.si,
      appLockEnabled: prefs.getBool(_kAppLockEnabled) ?? false,
      appLockPin: prefs.getString(_kAppLockPin) ?? '',
      lockOnBackground: prefs.getBool(_kLockOnBackground) ?? true,
      darkMode: prefs.getBool(_kDarkMode) ?? false,
      amoledMode: prefs.getBool(_kAmoledMode) ?? false,
      themeColorHex: prefs.getString(_kThemeColorHex) ?? '#1B7F4B',
      buttonRadius: (prefs.getInt(_kButtonRadius) ?? 10).clamp(0, 28),
      recentBillsLimit: _normalizeRecentLimit(
        prefs.getInt(_kRecentBillsLimit) ?? 5,
      ),
      firebaseSyncBillInterval:
          (prefs.getInt(_kFirebaseSyncBillInterval) ?? 1).clamp(1, 1000),
      crossDeviceSyncEnabled: prefs.getBool(_kCrossDeviceSync) ?? false,
      isMainDevice: prefs.getBool(_kIsMainDevice) ?? true,
      lastCrossDeviceSyncAt: prefs.getString(_kLastCrossDeviceSyncAt) ?? '',
      quickActions: prefs.getStringList(_kQuickActions) ??
          ShopSettings.defaultQuickActions,
      userAgreementAccepted: prefs.getBool(_kUserAgreementAccepted) ?? false,
      showBrandingFooter: prefs.getBool(_kShowBrandingFooter) ?? true,
      bankName: prefs.getString(_kBankName) ?? '',
      bankAccountName: prefs.getString(_kBankAccountName) ?? '',
      bankAccountNumber: prefs.getString(_kBankAccountNumber) ?? '',
      bankBranch: prefs.getString(_kBankBranch) ?? '',
      showBankDetailsOnBill: prefs.getBool(_kShowBankDetailsOnBill) ?? true,
      autoRefreshSeconds: prefs.getInt(_kAutoRefreshSeconds) ?? 0,
      setupCompleted: setupCompleted,
      signedInPhone: prefs.getString(_kSignedInPhone) ?? '',
      phoneSignInCompleted: prefs.getBool(_kPhoneSignInCompleted) ?? false,
      licenseKey: prefs.getString(_kLicenseKey) ?? '',
      firebaseAutoSyncEnabled: prefs.getBool(_kFirebaseAutoSync) ?? false,
      lastFirebaseSyncAt: prefs.getString(_kLastFirebaseSyncAt) ?? '',
      lastGoogleDriveBackupAt: prefs.getString(_kLastDriveBackupAt) ?? '',
      simplePosMode: prefs.getBool(_kSimplePosMode) ?? false,
    );
  }

  Future<void> saveSettings(ShopSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanedPhones = settings.phones
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    await prefs.setString(_kShopNameSi, settings.shopNameSi);
    await prefs.setString(_kShopNameEn, settings.shopNameEn);
    await prefs.setString(_kAddress, settings.address);
    await prefs.setStringList(_kPhones, cleanedPhones);
    await prefs.setString(_kLegacyPhone, cleanedPhones.join(' / '));
    await prefs.setDouble(_kCommission, settings.commissionPercent);
    await prefs.setInt(_kThermalLogoScale, settings.thermalLogoScale);
    await prefs.setBool(
      _kShowShopDetailsOnBill,
      settings.showShopDetailsOnBill,
    );
    await prefs.setString(_kFooterSi, settings.receiptFooterSi);
    await prefs.setString(_kFooterEn, settings.receiptFooterEn);
    await prefs.setDouble(_kFooterFontSize, settings.footerFontSize);
    await prefs.setBool(_kFooterBold, settings.footerBold);
    await prefs.setBool(_kFooterItalic, settings.footerItalic);
    await prefs.setBool(_kFooterUnderline, settings.footerUnderline);
    await prefs.setString(_kPrinterType, settings.printerType.dbValue);
    await prefs.setString(_kPrinterIp, settings.printerIp);
    await prefs.setInt(_kPrinterPort, settings.printerPort);
    await prefs.setString(_kBtName, settings.bluetoothPrinterName);
    await prefs.setString(_kBtAddress, settings.bluetoothPrinterAddress);
    await prefs.setString(_kUsbName, settings.usbPrinterName);
    await prefs.setInt(_kUsbVendorId, settings.usbVendorId);
    await prefs.setInt(_kUsbProductId, settings.usbProductId);
    await prefs.setInt(_kPaperWidth, settings.paperWidth.mm);
    await prefs.setInt(_kPrintContrast, settings.printContrast);
    await prefs.setInt(
      _kBillFontScalePercent,
      settings.billFontScalePercent.clamp(80, 140),
    );
    await prefs.setString(
      _kLanguage,
      settings.language == AppLanguage.en ? 'en' : 'si',
    );
    await prefs.setBool(_kAppLockEnabled, settings.appLockEnabled);
    await prefs.setString(_kAppLockPin, settings.appLockPin);
    await prefs.setBool(_kLockOnBackground, settings.lockOnBackground);
    await prefs.setBool(_kDarkMode, settings.darkMode);
    await prefs.setBool(_kAmoledMode, settings.amoledMode);
    await prefs.setString(_kThemeColorHex, settings.themeColorHex);
    await prefs.setInt(_kButtonRadius, settings.buttonRadius.clamp(0, 28));
    await prefs.setInt(
      _kRecentBillsLimit,
      _normalizeRecentLimit(settings.recentBillsLimit),
    );
    await prefs.setInt(
      _kFirebaseSyncBillInterval,
      settings.firebaseSyncBillInterval.clamp(1, 1000),
    );
    await prefs.setBool(_kCrossDeviceSync, settings.crossDeviceSyncEnabled);
    await prefs.setBool(_kIsMainDevice, settings.isMainDevice);
    await prefs.setString(
      _kLastCrossDeviceSyncAt,
      settings.lastCrossDeviceSyncAt,
    );
    await prefs.setStringList(_kQuickActions, settings.quickActions);
    await prefs.setBool(_kUserAgreementAccepted, settings.userAgreementAccepted);
    await prefs.setBool(_kShowBrandingFooter, settings.showBrandingFooter);
    await prefs.setString(_kBankName, settings.bankName);
    await prefs.setString(_kBankAccountName, settings.bankAccountName);
    await prefs.setString(_kBankAccountNumber, settings.bankAccountNumber);
    await prefs.setString(_kBankBranch, settings.bankBranch);
    await prefs.setBool(_kShowBankDetailsOnBill, settings.showBankDetailsOnBill);
    await prefs.setInt(_kAutoRefreshSeconds, settings.autoRefreshSeconds);
    await prefs.setBool(_kSetupCompleted, settings.setupCompleted);
    await prefs.setString(_kSignedInPhone, settings.signedInPhone);
    await prefs.setBool(_kPhoneSignInCompleted, settings.phoneSignInCompleted);
    await prefs.setString(_kLicenseKey, settings.licenseKey);
    await prefs.setBool(_kFirebaseAutoSync, settings.firebaseAutoSyncEnabled);
    await prefs.setString(_kLastFirebaseSyncAt, settings.lastFirebaseSyncAt);
    await prefs.setString(
      _kLastDriveBackupAt,
      settings.lastGoogleDriveBackupAt,
    );
    await prefs.setBool(_kSimplePosMode, settings.simplePosMode);

    if (settings.companyLogoPath != null) {
      await prefs.setString(_kCompanyLogo, settings.companyLogoPath!);
    } else {
      await prefs.remove(_kCompanyLogo);
    }

    if (settings.thermalHeaderPath != null) {
      await prefs.setString(_kThermalHeader, settings.thermalHeaderPath!);
    } else {
      await prefs.remove(_kThermalHeader);
    }
  }

  static const Set<String> allowedImageExtensions = {
    '.png',
    '.jpg',
    '.jpeg',
    '.webp',
  };

  static String sanitizeImageExtension(String rawExt) {
    final lower = rawExt.trim().toLowerCase();
    return allowedImageExtensions.contains(lower) ? lower : '.png';
  }

  static String _sanitizeBaseName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return cleaned.isEmpty ? 'branding' : cleaned;
  }

  /// Copies a user-picked image into app-private storage so it persists offline.
  Future<String> persistBrandingImage({
    required String sourcePath,
    required String targetFileName,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final brandingDir = Directory(p.join(docsDir.path, 'branding'));
    if (!brandingDir.existsSync()) {
      brandingDir.createSync(recursive: true);
    }
    final safeExt = sanitizeImageExtension(p.extension(sourcePath));
    final safeBase = _sanitizeBaseName(targetFileName);
    final destPath = p.join(brandingDir.path, '$safeBase$safeExt');
    final copied = await File(sourcePath).copy(destPath);
    return copied.path;
  }

  /// Writes raw image bytes (e.g. from a JSON backup restore) into app-private branding storage.
  Future<String> persistBrandingImageBytes({
    required Uint8List bytes,
    required String targetFileName,
    String extension = '.png',
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final brandingDir = Directory(p.join(docsDir.path, 'branding'));
    if (!brandingDir.existsSync()) {
      brandingDir.createSync(recursive: true);
    }
    final safeExt = sanitizeImageExtension(extension);
    final safeBase = _sanitizeBaseName(targetFileName);
    final destPath = p.join(brandingDir.path, '$safeBase$safeExt');
    final file = File(destPath);
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static int _normalizeRecentLimit(int raw) {
    if (raw == 0 || raw == 5 || raw == 10 || raw == 20) return raw;
    if (raw < 0) return 0;
    if (raw <= 5) return 5;
    if (raw <= 10) return 10;
    return 20;
  }
}
