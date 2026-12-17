import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../l10n/app_strings.dart';

enum PaperWidth {
  mm58(58, 384),
  mm80(80, 576);

  final int mm;
  final int pixelWidth;
  const PaperWidth(this.mm, this.pixelWidth);

  static PaperWidth fromMm(int mm) {
    return mm == 58 ? PaperWidth.mm58 : PaperWidth.mm80;
  }
}

enum PrinterConnectionType {
  wifi('wifi'),
  bluetooth('bluetooth'),
  usb('usb');

  final String dbValue;
  const PrinterConnectionType(this.dbValue);

  static PrinterConnectionType fromDb(String? value) {
    if (value == 'bluetooth') return PrinterConnectionType.bluetooth;
    if (value == 'usb') return PrinterConnectionType.usb;
    return PrinterConnectionType.wifi;
  }
}

class ShopSettings {
  final String shopNameSi;
  final String shopNameEn;
  final String address;
  final List<String> phones;
  final double commissionPercent;
  final String? companyLogoPath;
  final String? thermalHeaderPath;
  final int thermalLogoScale; // 50, 75, or 100
  final bool showShopDetailsOnBill;
  final String receiptFooterSi;
  final String receiptFooterEn;
  final double footerFontSize; // 12.0 .. 30.0
  final bool footerBold;
  final bool footerItalic;
  final bool footerUnderline;
  final PrinterConnectionType printerType;
  final String printerIp;
  final int printerPort;
  final String bluetoothPrinterName;
  final String bluetoothPrinterAddress;
  final String usbPrinterName;
  final int usbVendorId;
  final int usbProductId;
  final PaperWidth paperWidth;
  final int printContrast; // 0 .. 100 (55 = normal)
  final int billFontScalePercent; // 80 .. 140 (100 = normal)
  final AppLanguage language;
  final bool appLockEnabled;
  final String appLockPin;
  final bool lockOnBackground;
  final bool darkMode;
  final bool amoledMode;
  final String themeColorHex; // e.g. '#1B7F4B'
  final int buttonRadius; // 2 (Square), 10 (Soft), 16 (Rounded), 24 (Pill)
  final int recentBillsLimit; // 5, 10, 20
  final int firebaseSyncBillInterval; // 1, 3, 5, or custom >= 1
  final bool crossDeviceSyncEnabled;
  final bool isMainDevice;
  final String lastCrossDeviceSyncAt;
  final List<String> quickActions;
  final bool userAgreementAccepted;
  final bool showBrandingFooter; // Full Access toggle for "Fruit Wholesale POS by Harshana / Contact +94750750651"
  final String bankName;
  final String bankAccountName;
  final String bankAccountNumber;
  final String bankBranch;
  final bool showBankDetailsOnBill;
  final int autoRefreshSeconds; // 0 = Off, 15, 30, 60, 300

  bool get hasBankDetails =>
      bankName.trim().isNotEmpty ||
      bankAccountName.trim().isNotEmpty ||
      bankAccountNumber.trim().isNotEmpty ||
      bankBranch.trim().isNotEmpty;

  static const List<String> defaultQuickActions = [
    'new_sale',
    'stock_in',
    'settle_credit',
    'vendor_settlement',
    'non_stock_bill',
    'return_item',
    'reports',
  ];
  final bool setupCompleted;
  final String signedInPhone;
  final bool phoneSignInCompleted;
  final String licenseKey;
  final bool firebaseAutoSyncEnabled;
  final String lastFirebaseSyncAt;
  final String lastGoogleDriveBackupAt;
  final bool simplePosMode;

  const ShopSettings({
    this.shopNameSi = 'ලංකා පළතුරු හෝල්සේල්',
    this.shopNameEn = 'Lanka Fruit Wholesale',
    this.address = 'Dambulla Dedicated Economic Centre',
    this.phones = const ['077 123 4567'],
    this.commissionPercent = 10.0,
    this.companyLogoPath,
    this.thermalHeaderPath,
    this.thermalLogoScale = 100,
    this.showShopDetailsOnBill = true,
    this.receiptFooterSi = 'ස්තූතියි! නැවත එන්න.',
    this.receiptFooterEn = 'Thank you! Come again.',
    this.footerFontSize = 20.0,
    this.footerBold = true,
    this.footerItalic = false,
    this.footerUnderline = false,
    this.printerType = PrinterConnectionType.wifi,
    this.printerIp = '192.168.1.100',
    this.printerPort = 9100,
    this.bluetoothPrinterName = '',
    this.bluetoothPrinterAddress = '',
    this.usbPrinterName = '',
    this.usbVendorId = 0,
    this.usbProductId = 0,
    this.paperWidth = PaperWidth.mm80,
    this.printContrast = 55,
    this.billFontScalePercent = 100,
    this.language = AppLanguage.si,
    this.appLockEnabled = false,
    this.appLockPin = '',
    this.lockOnBackground = true,
    this.darkMode = false,
    this.amoledMode = false,
    this.themeColorHex = '#1B7F4B',
    this.buttonRadius = 10,
    this.recentBillsLimit = 5,
    this.firebaseSyncBillInterval = 1,
    this.crossDeviceSyncEnabled = false,
    this.isMainDevice = true,
    this.lastCrossDeviceSyncAt = '',
    this.quickActions = defaultQuickActions,
    this.userAgreementAccepted = false,
    this.showBrandingFooter = true,
    this.bankName = '',
    this.bankAccountName = '',
    this.bankAccountNumber = '',
    this.bankBranch = '',
    this.showBankDetailsOnBill = true,
    this.autoRefreshSeconds = 0,
    this.setupCompleted = true,
    this.signedInPhone = '',
    this.phoneSignInCompleted = false,
    this.licenseKey = '',
    this.firebaseAutoSyncEnabled = false,
    this.lastFirebaseSyncAt = '',
    this.lastGoogleDriveBackupAt = '',
    this.simplePosMode = false,
  });

  String activeShopName(AppLanguage lang) =>
      lang == AppLanguage.si && shopNameSi.trim().isNotEmpty
          ? shopNameSi
          : shopNameEn;

  String activeFooter(AppLanguage lang) =>
      lang == AppLanguage.si ? receiptFooterSi : receiptFooterEn;

  String get formattedPhones =>
      phones.where((p) => p.trim().isNotEmpty).join(' / ');

  String get phone => formattedPhones;

  /// Parses [themeColorHex] (e.g. "#1B7F4B") into an ARGB int, defaulting to POS Green.
  int get themeColorValue {
    final cleaned = themeColorHex.trim().replaceAll('#', '').toUpperCase();
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return parsed;
    } else if (cleaned.length == 8) {
      final parsed = int.tryParse(cleaned, radix: 16);
      if (parsed != null) return parsed;
    }
    return 0xFF1B7F4B;
  }

  ShopSettings copyWith({
    String? shopNameSi,
    String? shopNameEn,
    String? address,
    List<String>? phones,
    double? commissionPercent,
    String? companyLogoPath,
    bool clearCompanyLogo = false,
    String? thermalHeaderPath,
    bool clearThermalHeader = false,
    int? thermalLogoScale,
    bool? showShopDetailsOnBill,
    String? receiptFooterSi,
    String? receiptFooterEn,
    double? footerFontSize,
    bool? footerBold,
    bool? footerItalic,
    bool? footerUnderline,
    PrinterConnectionType? printerType,
    String? printerIp,
    int? printerPort,
    String? bluetoothPrinterName,
    String? bluetoothPrinterAddress,
    String? usbPrinterName,
    int? usbVendorId,
    int? usbProductId,
    PaperWidth? paperWidth,
    int? printContrast,
    int? billFontScalePercent,
    AppLanguage? language,
    bool? appLockEnabled,
    String? appLockPin,
    bool? lockOnBackground,
    bool? darkMode,
    bool? amoledMode,
    String? themeColorHex,
    int? buttonRadius,
    int? recentBillsLimit,
    int? firebaseSyncBillInterval,
    bool? crossDeviceSyncEnabled,
    bool? isMainDevice,
    String? lastCrossDeviceSyncAt,
    List<String>? quickActions,
    bool? userAgreementAccepted,
    bool? showBrandingFooter,
    String? bankName,
    String? bankAccountName,
    String? bankAccountNumber,
    String? bankBranch,
    bool? showBankDetailsOnBill,
    int? autoRefreshSeconds,
    bool? setupCompleted,
    String? signedInPhone,
    bool? phoneSignInCompleted,
    String? licenseKey,
    bool? firebaseAutoSyncEnabled,
    String? lastFirebaseSyncAt,
    String? lastGoogleDriveBackupAt,
    bool? simplePosMode,
  }) {
    return ShopSettings(
      shopNameSi: shopNameSi ?? this.shopNameSi,
      shopNameEn: shopNameEn ?? this.shopNameEn,
      address: address ?? this.address,
      phones: phones ?? this.phones,
      commissionPercent: commissionPercent ?? this.commissionPercent,
      companyLogoPath:
          clearCompanyLogo ? null : (companyLogoPath ?? this.companyLogoPath),
      thermalHeaderPath: clearThermalHeader
          ? null
          : (thermalHeaderPath ?? this.thermalHeaderPath),
      thermalLogoScale: thermalLogoScale ?? this.thermalLogoScale,
      showShopDetailsOnBill:
          showShopDetailsOnBill ?? this.showShopDetailsOnBill,
      receiptFooterSi: receiptFooterSi ?? this.receiptFooterSi,
      receiptFooterEn: receiptFooterEn ?? this.receiptFooterEn,
      footerFontSize: footerFontSize ?? this.footerFontSize,
      footerBold: footerBold ?? this.footerBold,
      footerItalic: footerItalic ?? this.footerItalic,
      footerUnderline: footerUnderline ?? this.footerUnderline,
      printerType: printerType ?? this.printerType,
      printerIp: printerIp ?? this.printerIp,
      printerPort: printerPort ?? this.printerPort,
      bluetoothPrinterName:
          bluetoothPrinterName ?? this.bluetoothPrinterName,
      bluetoothPrinterAddress:
          bluetoothPrinterAddress ?? this.bluetoothPrinterAddress,
      usbPrinterName: usbPrinterName ?? this.usbPrinterName,
      usbVendorId: usbVendorId ?? this.usbVendorId,
      usbProductId: usbProductId ?? this.usbProductId,
      paperWidth: paperWidth ?? this.paperWidth,
      printContrast: printContrast ?? this.printContrast,
      billFontScalePercent: billFontScalePercent ?? this.billFontScalePercent,
      language: language ?? this.language,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockPin: appLockPin ?? this.appLockPin,
      lockOnBackground: lockOnBackground ?? this.lockOnBackground,
      darkMode: darkMode ?? this.darkMode,
      amoledMode: amoledMode ?? this.amoledMode,
      themeColorHex: themeColorHex ?? this.themeColorHex,
      buttonRadius: buttonRadius ?? this.buttonRadius,
      recentBillsLimit: recentBillsLimit ?? this.recentBillsLimit,
      firebaseSyncBillInterval:
          firebaseSyncBillInterval ?? this.firebaseSyncBillInterval,
      crossDeviceSyncEnabled:
          crossDeviceSyncEnabled ?? this.crossDeviceSyncEnabled,
      isMainDevice: isMainDevice ?? this.isMainDevice,
      lastCrossDeviceSyncAt:
          lastCrossDeviceSyncAt ?? this.lastCrossDeviceSyncAt,
      quickActions: quickActions ?? this.quickActions,
      userAgreementAccepted:
          userAgreementAccepted ?? this.userAgreementAccepted,
      showBrandingFooter: showBrandingFooter ?? this.showBrandingFooter,
      bankName: bankName ?? this.bankName,
      bankAccountName: bankAccountName ?? this.bankAccountName,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      bankBranch: bankBranch ?? this.bankBranch,
      showBankDetailsOnBill:
          showBankDetailsOnBill ?? this.showBankDetailsOnBill,
      autoRefreshSeconds: autoRefreshSeconds ?? this.autoRefreshSeconds,
      setupCompleted: setupCompleted ?? this.setupCompleted,
      signedInPhone: signedInPhone ?? this.signedInPhone,
      phoneSignInCompleted: phoneSignInCompleted ?? this.phoneSignInCompleted,
      licenseKey: licenseKey ?? this.licenseKey,
      firebaseAutoSyncEnabled:
          firebaseAutoSyncEnabled ?? this.firebaseAutoSyncEnabled,
      lastFirebaseSyncAt: lastFirebaseSyncAt ?? this.lastFirebaseSyncAt,
      lastGoogleDriveBackupAt:
          lastGoogleDriveBackupAt ?? this.lastGoogleDriveBackupAt,
      simplePosMode: simplePosMode ?? this.simplePosMode,
    );
  }

  Map<String, dynamic> toBackupMap() {
    return {
      'shop_name_si': shopNameSi,
      'shop_name_en': shopNameEn,
      'address': address,
      'phones': phones,
      'commission_percent': commissionPercent,
      'thermal_logo_scale': thermalLogoScale,
      'show_shop_details_on_bill': showShopDetailsOnBill,
      'receipt_footer_si': receiptFooterSi,
      'receipt_footer_en': receiptFooterEn,
      'footer_font_size': footerFontSize,
      'footer_bold': footerBold,
      'footer_italic': footerItalic,
      'footer_underline': footerUnderline,
      'printer_type': printerType.dbValue,
      'printer_ip': printerIp,
      'printer_port': printerPort,
      'bluetooth_printer_name': bluetoothPrinterName,
      'bluetooth_printer_address': bluetoothPrinterAddress,
      'usb_printer_name': usbPrinterName,
      'usb_vendor_id': usbVendorId,
      'usb_product_id': usbProductId,
      'paper_width_mm': paperWidth.mm,
      'print_contrast': printContrast,
      'bill_font_scale_percent': billFontScalePercent,
      'language': language == AppLanguage.en ? 'en' : 'si',
      'lock_on_background': lockOnBackground,
      'dark_mode': darkMode,
      'amoled_mode': amoledMode,
      'theme_color_hex': themeColorHex,
      'button_radius': buttonRadius,
      'recent_bills_limit': recentBillsLimit,
      'firebase_sync_bill_interval': firebaseSyncBillInterval,
      'quick_actions': quickActions,
      'user_agreement_accepted': userAgreementAccepted,
      'show_branding_footer': showBrandingFooter,
      'bank_name': bankName,
      'bank_account_name': bankAccountName,
      'bank_account_number': bankAccountNumber,
      'bank_branch': bankBranch,
      'show_bank_details_on_bill': showBankDetailsOnBill,
      'auto_refresh_seconds': autoRefreshSeconds,
      'setup_completed': setupCompleted,
      'firebase_auto_sync_enabled': firebaseAutoSyncEnabled,
      'simple_pos_mode': simplePosMode,
    };
  }

  factory ShopSettings.fromBackupMap(
    Map<String, dynamic> map, {
    String? companyLogoPath,
    String? thermalHeaderPath,
  }) {
    final rawPhones = map['phones'];
    final phones = rawPhones is List
        ? rawPhones.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final rawScale = (map['thermal_logo_scale'] as num?)?.toInt() ?? 100;
    final logoScale =
        (rawScale == 50 || rawScale == 75 || rawScale == 100) ? rawScale : 100;

    return ShopSettings(
      shopNameSi: (map['shop_name_si'] as String?) ?? 'ලංකා පළතුරු හෝල්සේල්',
      shopNameEn: (map['shop_name_en'] as String?) ?? 'Lanka Fruit Wholesale',
      address: (map['address'] as String?) ?? '',
      phones: phones.isNotEmpty ? phones : const ['077 123 4567'],
      commissionPercent:
          (map['commission_percent'] as num?)?.toDouble() ?? 10.0,
      companyLogoPath: companyLogoPath,
      thermalHeaderPath: thermalHeaderPath,
      thermalLogoScale: logoScale,
      showShopDetailsOnBill:
          (map['show_shop_details_on_bill'] as bool?) ?? true,
      receiptFooterSi:
          (map['receipt_footer_si'] as String?) ?? 'ස්තූතියි! නැවත එන්න.',
      receiptFooterEn:
          (map['receipt_footer_en'] as String?) ?? 'Thank you! Come again.',
      footerFontSize:
          ((map['footer_font_size'] as num?)?.toDouble() ?? 20.0)
              .clamp(12.0, 30.0),
      footerBold: (map['footer_bold'] as bool?) ?? true,
      footerItalic: (map['footer_italic'] as bool?) ?? false,
      footerUnderline: (map['footer_underline'] as bool?) ?? false,
      printerType: PrinterConnectionType.fromDb(map['printer_type'] as String?),
      printerIp: (map['printer_ip'] as String?) ?? '192.168.1.100',
      printerPort: (map['printer_port'] as num?)?.toInt() ?? 9100,
      bluetoothPrinterName: (map['bluetooth_printer_name'] as String?) ?? '',
      bluetoothPrinterAddress:
          (map['bluetooth_printer_address'] as String?) ?? '',
      usbPrinterName: (map['usb_printer_name'] as String?) ?? '',
      usbVendorId: (map['usb_vendor_id'] as num?)?.toInt() ?? 0,
      usbProductId: (map['usb_product_id'] as num?)?.toInt() ?? 0,
      paperWidth:
          PaperWidth.fromMm((map['paper_width_mm'] as num?)?.toInt() ?? 80),
      printContrast:
          ((map['print_contrast'] as num?)?.toInt() ?? 55).clamp(0, 100),
      billFontScalePercent:
          ((map['bill_font_scale_percent'] as num?)?.toInt() ?? 100)
              .clamp(80, 140),
      language: (map['language'] as String?) == 'en'
          ? AppLanguage.en
          : AppLanguage.si,
      appLockEnabled: false,
      appLockPin: '',
      lockOnBackground: (map['lock_on_background'] as bool?) ?? true,
      darkMode: (map['dark_mode'] as bool?) ?? false,
      amoledMode: (map['amoled_mode'] as bool?) ?? false,
      themeColorHex: (map['theme_color_hex'] as String?) ?? '#1B7F4B',
      buttonRadius:
          ((map['button_radius'] as num?)?.toInt() ?? 10).clamp(0, 28),
      recentBillsLimit: _normalizeRecentBillsLimit(
          (map['recent_bills_limit'] as num?)?.toInt() ?? 5),
      firebaseSyncBillInterval:
          ((map['firebase_sync_bill_interval'] as num?)?.toInt() ?? 1)
              .clamp(1, 1000),
      quickActions: map['quick_actions'] is List
          ? (map['quick_actions'] as List)
              .map((e) => '$e'.trim())
              .where((e) => e.isNotEmpty)
              .toList()
          : defaultQuickActions,
      userAgreementAccepted:
          (map['user_agreement_accepted'] as bool?) ?? false,
      showBrandingFooter: (map['show_branding_footer'] as bool?) ?? true,
      bankName: (map['bank_name'] as String?) ?? '',
      bankAccountName: (map['bank_account_name'] as String?) ?? '',
      bankAccountNumber: (map['bank_account_number'] as String?) ?? '',
      bankBranch: (map['bank_branch'] as String?) ?? '',
      showBankDetailsOnBill:
          (map['show_bank_details_on_bill'] as bool?) ?? true,
      autoRefreshSeconds:
          (map['auto_refresh_seconds'] as num?)?.toInt() ?? 0,
      setupCompleted: (map['setup_completed'] as bool?) ?? true,
      firebaseAutoSyncEnabled:
          (map['firebase_auto_sync_enabled'] as bool?) ?? false,
      simplePosMode: (map['simple_pos_mode'] as bool?) ?? false,
    );
  }

  static const String pinHashPrefix = 'sha256_pin:';

  static String hashPin(String pin) {
    final rng = Random.secure();
    final saltBytes = List<int>.generate(8, (_) => rng.nextInt(256));
    final saltHex = saltBytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final digest = sha256.convert(utf8.encode('POS_PIN:$saltHex:$pin')).toString();
    return '$pinHashPrefix$saltHex:$digest';
  }

  static bool isPinConfigured(String stored) =>
      stored.startsWith(pinHashPrefix) || RegExp(r'^\d{4}$').hasMatch(stored);

  static bool verifyStoredPin(String entered, String stored) {
    if (stored.isEmpty) return false;
    if (stored.startsWith(pinHashPrefix)) {
      final parts = stored.substring(pinHashPrefix.length).split(':');
      if (parts.length != 2) return false;
      final expected =
          sha256.convert(utf8.encode('POS_PIN:${parts[0]}:$entered')).toString();
      return _constantTimeEquals(expected, parts[1]);
    }
    return _constantTimeEquals(entered, stored);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static int _normalizeRecentBillsLimit(int raw) {
    // 0 = Today's Full Bills
    if (raw == 0 || raw == 5 || raw == 10 || raw == 20) return raw;
    if (raw < 0) return 0;
    if (raw <= 5) return 5;
    if (raw <= 10) return 10;
    return 20;
  }
}
