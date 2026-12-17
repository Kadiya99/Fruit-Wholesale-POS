import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/shop_settings.dart';
import 'database_service.dart';
import 'firebase_sync_service.dart';
import 'settings_service.dart';

class BackupService {
  final DatabaseService _db;
  final SettingsService _settingsService;

  BackupService(this._db, [SettingsService? settingsService])
      : _settingsService = settingsService ?? SettingsService();

  static String normalizePhoneForOwnership(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    return digits.length > 9 ? digits.substring(digits.length - 9) : digits;
  }

  /// Verifies offline backup ownership: restores ONLY when either Phone Number
  /// OR Firebase UID matches the current signed-in user/shop account.
  static bool isBackupOwnerAuthorized({
    required String backupOwnerPhone,
    required String backupOwnerUid,
    required String currentPhone,
    required String currentUid,
    List<String> currentShopPhones = const [],
  }) {
    final bPhone = normalizePhoneForOwnership(backupOwnerPhone);
    final bUid = backupOwnerUid.trim();
    final cUid = currentUid.trim();

    final localPhones = <String>{
      normalizePhoneForOwnership(currentPhone),
      ...currentShopPhones.map(normalizePhoneForOwnership),
    }..removeWhere((p) => p.isEmpty);

    final phoneMatched = bPhone.isNotEmpty && localPhones.contains(bPhone);
    final uidMatched = bUid.isNotEmpty && cUid.isNotEmpty && bUid == cUid;
    return phoneMatched || uidMatched;
  }

  static (String phone, String uid) extractBackupOwnerMetadata(
    Map<String, dynamic> decoded,
  ) {
    String phone =
        (decoded['backup_owner_phone_normalized'] ?? decoded['backup_owner_phone'] ?? '')
            .toString()
            .trim();
    if (phone.isEmpty && decoded['shop_settings'] is Map) {
      final sm = Map<String, dynamic>.from(decoded['shop_settings'] as Map);
      final signed = (sm['signed_in_phone'] ?? '').toString().trim();
      if (signed.isNotEmpty) {
        phone = signed;
      } else if (sm['phones'] is List && (sm['phones'] as List).isNotEmpty) {
        phone = (sm['phones'] as List).first.toString().trim();
      }
    }
    final uid = (decoded['backup_owner_uid'] ?? '').toString().trim();
    return (phone, uid);
  }

  Future<Map<String, dynamic>> buildFullBackupMap() async {
    final map = await _db.exportDatabaseToMap();
    final settings = await _settingsService.loadSettings();

    final ownerPhone = settings.signedInPhone.trim().isNotEmpty
        ? settings.signedInPhone.trim()
        : (settings.phones.isNotEmpty ? settings.phones.first.trim() : '');
    final ownerUid = FirebaseSyncService.currentAuthUser?.uid ?? '';
    map['backup_owner_phone'] = ownerPhone;
    map['backup_owner_phone_normalized'] =
        normalizePhoneForOwnership(ownerPhone);
    map['backup_owner_uid'] = ownerUid;

    map['shop_settings'] = settings.toBackupMap();
    map['branding_images'] = {
      'company_logo': await _encodeImageFile(settings.companyLogoPath),
      'thermal_header': await _encodeImageFile(settings.thermalHeaderPath),
    };
    return map;
  }

  Future<void> restoreFullBackupMap(
    Map<String, dynamic> decoded, {
    bool preserveLocalHardware = false,
    bool verifyOwnership = false,
  }) async {
    if (!decoded.containsKey('vendors')) {
      throw const FormatException('Invalid Fruit POS backup JSON file.');
    }

    if (verifyOwnership) {
      final currentSettings = await _settingsService.loadSettings();
      final (backupPhone, backupUid) = extractBackupOwnerMetadata(decoded);
      final currentUid = FirebaseSyncService.currentAuthUser?.uid ?? '';
      final ok = isBackupOwnerAuthorized(
        backupOwnerPhone: backupPhone,
        backupOwnerUid: backupUid,
        currentPhone: currentSettings.signedInPhone,
        currentUid: currentUid,
        currentShopPhones: currentSettings.phones,
      );
      if (!ok) {
        throw StateError(
          'Offline backup restore blocked: neither the Phone Number nor Firebase UID in this backup matches your account.',
        );
      }
    }

    await _db.importDatabaseFromMap(decoded);

    final rawSettings = decoded['shop_settings'];
    if (rawSettings is Map) {
      final settingsMap = Map<String, dynamic>.from(rawSettings);
      String? companyLogoPath;
      String? thermalHeaderPath;

      final rawImages = decoded['branding_images'];
      if (rawImages is Map) {
        companyLogoPath = await _restoreImageEntry(
          rawImages['company_logo'],
          targetFileName: 'company_logo',
        );
        thermalHeaderPath = await _restoreImageEntry(
          rawImages['thermal_header'],
          targetFileName: 'thermal_header',
        );
      }

      final currentSettings = await _settingsService.loadSettings();
      var restoredSettings = ShopSettings.fromBackupMap(
        settingsMap,
        companyLogoPath: companyLogoPath ?? currentSettings.companyLogoPath,
        thermalHeaderPath:
            thermalHeaderPath ?? currentSettings.thermalHeaderPath,
      ).copyWith(
        signedInPhone: currentSettings.signedInPhone,
        phoneSignInCompleted: currentSettings.phoneSignInCompleted,
        licenseKey: currentSettings.licenseKey,
        appLockEnabled: currentSettings.appLockEnabled,
        appLockPin: currentSettings.appLockPin,
        userAgreementAccepted: currentSettings.userAgreementAccepted,
        crossDeviceSyncEnabled: currentSettings.crossDeviceSyncEnabled,
        isMainDevice: currentSettings.isMainDevice,
        lastCrossDeviceSyncAt: currentSettings.lastCrossDeviceSyncAt,
        lastFirebaseSyncAt: currentSettings.lastFirebaseSyncAt,
        lastGoogleDriveBackupAt: currentSettings.lastGoogleDriveBackupAt,
      );
      if (preserveLocalHardware) {
        restoredSettings = restoredSettings.copyWith(
          printerType: currentSettings.printerType,
          printerIp: currentSettings.printerIp,
          printerPort: currentSettings.printerPort,
          bluetoothPrinterName: currentSettings.bluetoothPrinterName,
          bluetoothPrinterAddress: currentSettings.bluetoothPrinterAddress,
          usbPrinterName: currentSettings.usbPrinterName,
          usbVendorId: currentSettings.usbVendorId,
          usbProductId: currentSettings.usbProductId,
          darkMode: currentSettings.darkMode,
          amoledMode: currentSettings.amoledMode,
        );
      }
      await _settingsService.saveSettings(restoredSettings);
    }
  }

  Future<String> exportAndShareBackup() async {
    final map = await buildFullBackupMap();
    final jsonStr = const JsonEncoder.withIndent('  ').convert(map);

    final docsDir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(docsDir.path, 'backups'));
    if (!backupDir.existsSync()) {
      backupDir.createSync(recursive: true);
    }

    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final filePath = p.join(backupDir.path, 'fruit_pos_backup_$stamp.json');
    final file = File(filePath);
    await file.writeAsString(jsonStr, encoding: utf8);

    await Share.shareXFiles(
      [XFile(filePath)],
      subject: 'Fruit Wholesale POS Full Backup ($stamp)',
    );
    return filePath;
  }

  Future<bool> pickAndRestoreBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) {
      return false;
    }

    final file = File(result.files.single.path!);
    final raw = await file.readAsString(encoding: utf8);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid Fruit POS backup JSON file.');
    }

    await restoreFullBackupMap(decoded, verifyOwnership: true);
    return true;
  }

  Future<Map<String, dynamic>?> _encodeImageFile(String? path) async {
    if (path == null || path.trim().isEmpty) return null;
    final file = File(path);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    final ext = p.extension(path).isNotEmpty ? p.extension(path) : '.png';
    return {
      'ext': ext,
      'base64': base64Encode(bytes),
    };
  }

  Future<String?> _restoreImageEntry(
    dynamic entry, {
    required String targetFileName,
  }) async {
    if (entry is! Map) return null;
    final b64 = entry['base64'];
    if (b64 is! String || b64.isEmpty) return null;
    final ext = (entry['ext'] as String?) ?? '.png';
    final bytes = base64Decode(b64);
    return _settingsService.persistBrandingImageBytes(
      bytes: bytes,
      targetFileName: targetFileName,
      extension: ext,
    );
  }
}
