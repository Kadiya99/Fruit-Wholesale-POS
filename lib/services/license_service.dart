import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'ecdsa_p256.dart';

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
/// POS License generator app.
///
/// Supports:
/// - **v3 Asymmetric ECDSA P-256 Key (`FW3-YYYYMMDD-<86-char Base64URL>`)**:
///   Unforgeable offline signature verified with ONLY the embedded public key.
/// - **Auto 7-Day Free Trial (`TRIAL-YYYYMMDD`)**: capped strictly to 7 days.
/// - **Legacy v1 / v2 keys**: backward-compatible ONLY for already-issued keys
///   expiring on or before 2027-12-16.
class LicenseService {
  /// Embedded ECDSA P-256 Public Key (verify-only; safe for public repositories).
  static const String publicKeyXHex =
      '2A45E35D12FC7145D96D5FAB30DB589E445718CA5DC99C4976D23033754163C1';
  static const String publicKeyYHex =
      '4F1371300C9977EF73D2EBBA38A86251D6637B649E054F1730565710209C4DC4';

  /// Legacy v1/v2 verification salts (strictly capped to legacy expiry <= 2027-12-16).
  static const String secretSalt = 'FRUIT_WHOLESALE_POS_2026_LK_SALT_94750750651';
  static const String secretSaltV2 =
      'FWPOS_V2_PRO_94750750651_HARSHANA_SHA256_LOCK_2026';
  static const String _v2Alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final DateTime _legacyCutoffDate = DateTime(2027, 12, 16);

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

  /// Generates a one-time local 7-day free trial token (never valid beyond 7 days).
  static String generateAutoTrialKey({
    required String deviceId,
    DateTime? referenceDate,
  }) {
    final base = referenceDate ?? DateTime.now();
    final expiry = DateTime(base.year, base.month, base.day)
        .add(const Duration(days: freeTrialDays));
    final yyyymmdd = formatYyyyMmDd(expiry);
    return 'TRIAL-$yyyymmdd-${computeSignature(deviceId: deviceId, expiryYyyymmdd: 'TRIAL$yyyymmdd').substring(0, 8)}';
  }

  /// Legacy generator retained only for backward-compatibility unit tests & 7-day trial.
  static String generateLicenseKey({
    required String deviceId,
    DateTime? referenceDate,
    int durationDays = licenseValidityDays,
  }) {
    if (durationDays <= freeTrialDays) {
      return generateAutoTrialKey(
        deviceId: deviceId,
        referenceDate: referenceDate,
      );
    }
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
    String? overridePubXHex,
    String? overridePubYHex,
  }) {
    final rawTrimmed = licenseKey.trim();
    if (rawTrimmed.isEmpty) {
      return const LicenseVerificationResult(status: LicenseStatus.none);
    }

    final normalizedId = normalizeDeviceId(deviceId);
    if (normalizedId.isEmpty) {
      return const LicenseVerificationResult(status: LicenseStatus.invalid);
    }

    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);

    String yyyymmdd;
    bool signatureMatches = false;
    bool isLegacySymmetric = false;
    bool isAutoTrial = false;
    String normalizedKeyOut;

    // 1. v3 Asymmetric ECDSA P-256 key (case-sensitive Base64URL signature body)
    final v3Regex = RegExp(
      r'^[fF][wW]3-(\d{8})-([A-Za-z0-9_-]{86})$',
    );
    final v3Match = v3Regex.firstMatch(rawTrimmed);
    if (v3Match != null) {
      yyyymmdd = v3Match.group(1)!;
      final sigB64 = v3Match.group(2)!;
      normalizedKeyOut = 'FW3-$yyyymmdd-$sigB64';
      try {
        final padded = base64Url.normalize(sigB64);
        final sigBytes = Uint8List.fromList(base64Url.decode(padded));
        signatureMatches = EcdsaP256Verifier.verify(
          message: 'FW3|$normalizedId|$yyyymmdd',
          signature64: sigBytes,
          pubXHex: overridePubXHex ?? publicKeyXHex,
          pubYHex: overridePubYHex ?? publicKeyYHex,
        );
      } catch (_) {
        signatureMatches = false;
      }
    } else {
      final upper = rawTrimmed.toUpperCase();
      normalizedKeyOut = upper;

      // 2. Auto 7-Day Free Trial token: TRIAL-YYYYMMDD-8HEX (strictly capped <= today + 7d)
      final trialRegex = RegExp(r'^TRIAL-(\d{8})-([A-F0-9]{8})$');
      final trialMatch = trialRegex.firstMatch(upper);
      if (trialMatch != null) {
        isAutoTrial = true;
        yyyymmdd = trialMatch.group(1)!;
        final providedTag = trialMatch.group(2)!;
        final expectedTag = computeSignature(
          deviceId: normalizedId,
          expiryYyyymmdd: 'TRIAL$yyyymmdd',
        ).substring(0, 8);
        signatureMatches = _constantTimeEquals(providedTag, expectedTag);
      } else {
        // 3. Backward-compatible legacy v2 / v1 keys (capped to expiry <= 2027-12-16)
        isLegacySymmetric = true;
        final v2Regex = RegExp(
          r'^FW2-(\d{8})-([A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}-[A-F0-9]{2})$',
        );
        final v2Match = v2Regex.firstMatch(upper);
        if (v2Match != null) {
          yyyymmdd = v2Match.group(1)!;
          final providedBody = v2Match.group(2)!;
          final expectedBody = computeComplexV2Body(
            deviceId: normalizedId,
            expiryYyyymmdd: yyyymmdd,
          );
          signatureMatches = _constantTimeEquals(providedBody, expectedBody);
        } else {
          final v1Regex = RegExp(r'^(\d{8})-([A-F0-9]{16})$');
          final v1Match = v1Regex.firstMatch(upper);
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
      }
    }

    final parsedExpiry = _parseStrictYyyyMmDd(yyyymmdd);
    if (parsedExpiry == null || !signatureMatches) {
      return const LicenseVerificationResult(status: LicenseStatus.invalid);
    }

    // Legacy v1/v2 keys cannot extend past the migration cutoff date.
    if (isLegacySymmetric && parsedExpiry.isAfter(_legacyCutoffDate)) {
      return const LicenseVerificationResult(status: LicenseStatus.invalid);
    }

    final diffDays = parsedExpiry.difference(today).inDays;

    // Auto-trial tokens can never exceed 7 days from today.
    if (isAutoTrial && diffDays > freeTrialDays) {
      return const LicenseVerificationResult(status: LicenseStatus.invalid);
    }

    if (diffDays < 0) {
      return LicenseVerificationResult(
        status: LicenseStatus.expired,
        expiryDate: parsedExpiry,
        daysRemaining: 0,
        normalizedKey: normalizedKeyOut,
      );
    }

    return LicenseVerificationResult(
      status: LicenseStatus.valid,
      expiryDate: parsedExpiry,
      daysRemaining: diffDays,
      normalizedKey: normalizedKeyOut,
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
