import 'dart:convert';

import 'package:crypto/crypto.dart';

enum LicenseStatus {
  none,
  valid,
  expired,
  invalid,
}

class LicenseVerificationResult {
  final LicenseStatus status;
  final DateTime? expiryDate;
  final int daysRemaining;
  final String? normalizedKey;

  const LicenseVerificationResult({
    required this.status,
    this.expiryDate,
    this.daysRemaining = 0,
    this.normalizedKey,
  });

  bool get isFullAccess => status == LicenseStatus.valid;
  bool get isExpired => status == LicenseStatus.expired;
  bool get isInvalid => status == LicenseStatus.invalid;
  bool get isFreeTier => !isFullAccess;
}

/// Offline verifiable licensing engine shared with the companion
/// POS License (v1.1.5+) generator app.
///
/// Supports:
/// - v2 Complex Key: `FW2-YYYYMMDD-XXXX-XXXX-XXXX-XXXX-CC` (2-round SHA-256 + Base32 + checksum)
/// - v1 Legacy Key:  `YYYYMMDD-XXXXXXXXXXXXXXXX` (backward-compatible)
class LicenseService {
  /// Must stay identical between `POS`, `POS Windows`, and `POS License`.
  static const String secretSalt = 'FRUIT_WHOLESALE_POS_2026_LK_SALT_94750750651';
  static const String secretSaltV2 =
      'FWPOS_V2_PRO_94750750651_HARSHANA_SHA256_LOCK_2026';
  static const String _v2Alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// SMS number customers send their Device ID to for annual license activation.
  static const String licenseSmsNumber = '+94750750651';

  /// Default annual license validity window in days.
  static const int licenseValidityDays = 365;

  /// Automatic free trial duration for brand-new users.
  static const int freeTrialDays = 7;

  static String normalizeDeviceId(String raw) => raw.trim().toUpperCase();

  static String formatYyyyMmDd(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  static String computeSignature({
    required String deviceId,
    required String expiryYyyymmdd,
  }) {
    final normalizedId = normalizeDeviceId(deviceId);
    final payload = '$normalizedId$expiryYyyymmdd$secretSalt';
    final digest = sha256.convert(utf8.encode(payload)).toString();
    return digest.substring(0, 16).toUpperCase();
  }

  /// Computes the v2 complex key body `XXXX-XXXX-XXXX-XXXX-CC` using 2-round SHA-256 + Base32 + checksum.
  static String computeComplexV2Body({
    required String deviceId,
    required String expiryYyyymmdd,
  }) {
    final normId = normalizeDeviceId(deviceId);
    final r1 = sha256
        .convert(utf8.encode('V2|$normId|$expiryYyyymmdd|$secretSalt|$secretSaltV2'))
        .toString();
    final r2Bytes = sha256
        .convert(utf8.encode('$secretSaltV2::$r1::$normId::$expiryYyyymmdd'))
        .bytes;
    final buf = StringBuffer();
    for (int i = 0; i < 16; i++) {
      if (i > 0 && i % 4 == 0) buf.write('-');
      final idx = (r2Bytes[i] ^ r2Bytes[i + 16]) & 0x1F;
      buf.write(_v2Alphabet[idx]);
    }
    final grouped = buf.toString();
    final chk = sha256
        .convert(utf8.encode('CHK:$expiryYyyymmdd:$grouped:$secretSaltV2'))
        .toString()
        .substring(0, 2)
        .toUpperCase();
    return '$grouped-$chk';
  }

  static String generateLicenseKey({
    required String deviceId,
    DateTime? referenceDate,
    int durationDays = licenseValidityDays,
  }) {
    final base = referenceDate ?? DateTime.now();
    final expiry = DateTime(base.year, base.month, base.day)
        .add(Duration(days: durationDays));
    final yyyymmdd = formatYyyyMmDd(expiry);
    final body = computeComplexV2Body(
      deviceId: deviceId,
      expiryYyyymmdd: yyyymmdd,
    );
    return 'FW2-$yyyymmdd-$body';
  }

  /// Legacy v1 key format (YYYYMMDD-16HEX) retained for backward-compatibility tests.
  static String generateLegacyV1LicenseKey({
    required String deviceId,
    DateTime? referenceDate,
    int durationDays = licenseValidityDays,
  }) {
    final base = referenceDate ?? DateTime.now();
    final expiry = DateTime(base.year, base.month, base.day)
        .add(Duration(days: durationDays));
    final yyyymmdd = formatYyyyMmDd(expiry);
    final sig = computeSignature(deviceId: deviceId, expiryYyyymmdd: yyyymmdd);
    return '$yyyymmdd-$sig';
  }

  static LicenseVerificationResult verifyLicenseKey({
    required String deviceId,
    required String licenseKey,
    DateTime? now,
  }) {
    final trimmed = licenseKey.trim().toUpperCase();
    if (trimmed.isEmpty) {
      return const LicenseVerificationResult(status: LicenseStatus.none);
    }

    final normalizedId = normalizeDeviceId(deviceId);
    if (normalizedId.isEmpty) {
      return const LicenseVerificationResult(status: LicenseStatus.invalid);
    }

    String yyyymmdd;
    bool signatureMatches = false;

    final v2Regex = RegExp(
      r'^FW2-(\d{8})-([A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-F0-9]{2})$',
    );
    final v2Match = v2Regex.firstMatch(trimmed);
    if (v2Match != null) {
      yyyymmdd = v2Match.group(1)!;
      final providedBody = v2Match.group(2)!;
      final expectedBody = computeComplexV2Body(
        deviceId: normalizedId,
        expiryYyyymmdd: yyyymmdd,
      );
      signatureMatches = _constantTimeEquals(providedBody, expectedBody);
    } else {
      // Backward-compatible v1 legacy key format: YYYYMMDD-XXXXXXXXXXXXXXXX
      final v1Regex = RegExp(r'^(\d{8})-([A-F0-9]{16})$');
      final v1Match = v1Regex.firstMatch(trimmed);
      if (v1Match == null) {
        return const LicenseVerificationResult(status: LicenseStatus.invalid);
      }
      yyyymmdd = v1Match.group(1)!;
      final providedSig = v1Match.group(2)!;
      final expectedSig = computeSignature(
        deviceId: normalizedId,
        expiryYyyymmdd: yyyymmdd,
      );
      signatureMatches = _constantTimeEquals(providedSig, expectedSig);
    }

    final parsedExpiry = _parseStrictYyyyMmDd(yyyymmdd);
    if (parsedExpiry == null || !signatureMatches) {
      return const LicenseVerificationResult(status: LicenseStatus.invalid);
    }

    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final diffDays = parsedExpiry.difference(today).inDays;

    if (diffDays < 0) {
      return LicenseVerificationResult(
        status: LicenseStatus.expired,
        expiryDate: parsedExpiry,
        daysRemaining: 0,
        normalizedKey: trimmed,
      );
    }

    return LicenseVerificationResult(
      status: LicenseStatus.valid,
      expiryDate: parsedExpiry,
      daysRemaining: diffDays,
      normalizedKey: trimmed,
    );
  }

  static DateTime? _parseStrictYyyyMmDd(String raw) {
    if (raw.length != 8) return null;
    final y = int.tryParse(raw.substring(0, 4));
    final m = int.tryParse(raw.substring(4, 6));
    final d = int.tryParse(raw.substring(6, 8));
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return dt;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
