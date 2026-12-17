import 'dart:convert';

import 'package:http/http.dart' as http;

import 'app_log_service.dart';
import 'firebase_sync_service.dart';
import 'license_service.dart';

class CloudLicenseRecord {
  final String deviceId;
  final String phone;
  final String platform;
  final String appVersion;
  final String licenseKey;
  final String status; // pending | trial | issued | revoked
  final int planDays;
  final String planLabel;
  final bool trialUsed;
  final String comment;
  final String expiryDate;
  final String requestedAt;
  final String issuedAt;
  final String updatedAt;

  const CloudLicenseRecord({
    required this.deviceId,
    required this.phone,
    this.platform = 'android',
    this.appVersion = '1.2.2',
    this.licenseKey = '',
    this.status = 'pending',
    this.planDays = 0,
    this.planLabel = '',
    this.trialUsed = false,
    this.comment = '',
    this.expiryDate = '',
    this.requestedAt = '',
    this.issuedAt = '',
    this.updatedAt = '',
  });

  bool get isRevoked => status == 'revoked';
  bool get isTrial => status == 'trial';
}

class CloudLicenseLookupResult {
  final CloudLicenseRecord? record;
  final bool notFound;
  final bool reachable;

  const CloudLicenseLookupResult({
    this.record,
    this.notFound = false,
    this.reachable = false,
  });
}

/// Syncs and verifies device licenses in Cloud Firestore (`pos_licenses/{deviceId}`)
/// via Firestore REST API so it works immediately on Phone Sign-In & reinstalls
/// before Google Sign-In, while keeping `pos_accounts/{uid}` strictly private.
class FirebaseLicenseService {
  static const String defaultProjectId = 'fruit-wholesale-pos';
  static const Duration _timeout = Duration(seconds: 7);

  static Future<String> _resolveProjectId() async {
    final active = FirebaseSyncService.activeProjectId;
    if (active != null && active.trim().isNotEmpty) return active.trim();
    final saved = await FirebaseSyncService.loadSavedRuntimeConfig();
    if (saved != null && saved.projectId.trim().isNotEmpty) {
      return saved.projectId.trim();
    }
    return defaultProjectId;
  }

  static String normalizePhoneDigits(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 9) return digits.substring(digits.length - 9);
    return digits;
  }

  static Uri _docUri(String projectId, String deviceId) {
    final norm = LicenseService.normalizeDeviceId(deviceId);
    return Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents/pos_licenses/${Uri.encodeComponent(norm)}',
    );
  }

  /// Detailed lookup distinguishing between 404 (brand-new user), existing record, and offline.
  static Future<CloudLicenseLookupResult> lookupLicenseForDevice({
    required String deviceId,
  }) async {
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (normId.isEmpty) {
      return const CloudLicenseLookupResult(reachable: false);
    }
    try {
      final projectId = await _resolveProjectId();
      final res = await http.get(_docUri(projectId, normId)).timeout(_timeout);
      if (res.statusCode == 404) {
        return const CloudLicenseLookupResult(notFound: true, reachable: true);
      }
      if (res.statusCode >= 400) {
        AppLogService.instance.warn(
          'LicenseCloud',
          'Firestore license check returned HTTP ${res.statusCode}',
          details: res.body,
        );
        return const CloudLicenseLookupResult(reachable: false);
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return const CloudLicenseLookupResult(reachable: false);
      }
      final fields = decoded['fields'];
      if (fields is! Map<String, dynamic>) {
        return const CloudLicenseLookupResult(notFound: true, reachable: true);
      }
      return CloudLicenseLookupResult(
        record: _parseRecord(fields, normId),
        notFound: false,
        reachable: true,
      );
    } catch (e) {
      AppLogService.instance.warn(
        'LicenseCloud',
        'Could not check Firebase license (offline or unreachable)',
        details: '$e',
      );
      return const CloudLicenseLookupResult(reachable: false);
    }
  }

  /// Fetches the license record for this device from Firebase Firestore.
  static Future<CloudLicenseRecord?> fetchLicenseForDevice({
    required String deviceId,
  }) async {
    final res = await lookupLicenseForDevice(deviceId: deviceId);
    return res.record;
  }

  /// Saves/registers a device license (active `issued` key, automatic `trial` key,
  /// or `pending` request) while preserving any admin `comment` and `trial_used` flag.
  static Future<bool> upsertLicenseRecord({
    required String deviceId,
    required String phone,
    String licenseKey = '',
    String expiryDate = '',
    String statusOverride = '',
    int planDays = 0,
    String planLabel = '',
    bool trialUsed = false,
    String appVersion = '1.2.2',
    String platform = 'android',
  }) async {
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (normId.isEmpty) return false;
    final trimmedKey = licenseKey.trim();
    final cleanKey = trimmedKey.toUpperCase().startsWith('FW3-')
        ? 'FW3-${trimmedKey.substring(4)}'
        : trimmedKey.toUpperCase();
    final isIssued = cleanKey.isNotEmpty;
    final nowIso = DateTime.now().toIso8601String();

    try {
      final projectId = await _resolveProjectId();
      final existing = await fetchLicenseForDevice(deviceId: normId);

      // Never overwrite an already-issued valid license (or revoked status) with an empty pending record
      if (!isIssued && existing != null) {
        if (existing.isRevoked) return true;
        if (existing.licenseKey.trim().isNotEmpty) {
          final check = LicenseService.verifyLicenseKey(
            deviceId: normId,
            licenseKey: existing.licenseKey,
          );
          if (check.isFullAccess) {
            return true;
          }
        }
      }

      final effectiveStatus = statusOverride.isNotEmpty
          ? statusOverride
          : (isIssued ? 'issued' : 'pending');
      final effectiveTrialUsed =
          trialUsed || effectiveStatus == 'trial' || (existing?.trialUsed ?? false);
      final effectivePlanDays = planDays > 0
          ? planDays
          : (existing != null && existing.planDays > 0 ? existing.planDays : 0);
      final effectivePlanLabel = planLabel.isNotEmpty
          ? planLabel
          : (existing != null && existing.planLabel.isNotEmpty
              ? existing.planLabel
              : (effectiveStatus == 'trial' ? '7-Day Free Trial' : ''));
      final preservedComment = existing?.comment ?? '';

      final fields = <String, dynamic>{
        'device_id': _strVal(normId),
        'phone': _strVal(phone.trim()),
        'phone_normalized': _strVal(normalizePhoneDigits(phone)),
        'platform': _strVal(platform),
        'app_version': _strVal(appVersion),
        'license_key': _strVal(cleanKey),
        'status': _strVal(effectiveStatus),
        'plan_days': {'integerValue': '$effectivePlanDays'},
        'plan_label': _strVal(effectivePlanLabel),
        'trial_used': {'booleanValue': effectiveTrialUsed},
        'comment': _strVal(preservedComment),
        'expiry_date': _strVal(expiryDate),
        'requested_at': _strVal(
          existing != null && existing.requestedAt.isNotEmpty
              ? existing.requestedAt
              : nowIso,
        ),
        'issued_at': _strVal(
          isIssued
              ? (existing != null && existing.issuedAt.isNotEmpty
                  ? existing.issuedAt
                  : nowIso)
              : '',
        ),
        'updated_at': _strVal(nowIso),
      };

      final res = await http
          .patch(
            _docUri(projectId, normId),
            headers: const {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode({'fields': fields}),
          )
          .timeout(_timeout);

      if (res.statusCode >= 400) {
        AppLogService.instance.warn(
          'LicenseCloud',
          'Failed to save license to Firebase (HTTP ${res.statusCode})',
          details: res.body,
        );
        return false;
      }

      AppLogService.instance.info(
        'LicenseCloud',
        'Saved license status "$effectiveStatus" to Firebase',
        details: 'DeviceID: $normId | Phone: ${phone.trim()}',
      );
      return true;
    } catch (e) {
      AppLogService.instance.warn(
        'LicenseCloud',
        'Could not save license record to Firebase',
        details: '$e',
      );
      return false;
    }
  }

  static Map<String, dynamic> _strVal(String v) => {'stringValue': v};

  static String _readStr(Map<String, dynamic> fields, String key) {
    final v = fields[key];
    if (v is Map && v['stringValue'] != null) {
      return v['stringValue'].toString();
    }
    return '';
  }

  static int _readInt(Map<String, dynamic> fields, String key) {
    final v = fields[key];
    if (v is Map && v['integerValue'] != null) {
      return int.tryParse(v['integerValue'].toString()) ?? 0;
    }
    if (v is Map && v['doubleValue'] != null) {
      return (v['doubleValue'] as num).toInt();
    }
    return 0;
  }

  static bool _readBool(Map<String, dynamic> fields, String key) {
    final v = fields[key];
    if (v is Map && v['booleanValue'] is bool) {
      return v['booleanValue'] as bool;
    }
    return false;
  }

  static CloudLicenseRecord _parseRecord(
    Map<String, dynamic> fields,
    String fallbackId,
  ) {
    final id = _readStr(fields, 'device_id');
    return CloudLicenseRecord(
      deviceId: id.isNotEmpty ? id : fallbackId,
      phone: _readStr(fields, 'phone'),
      platform: _readStr(fields, 'platform').isNotEmpty
          ? _readStr(fields, 'platform')
          : 'android',
      appVersion: _readStr(fields, 'app_version'),
      licenseKey: _readStr(fields, 'license_key'),
      status: _readStr(fields, 'status').isNotEmpty
          ? _readStr(fields, 'status')
          : 'pending',
      planDays: _readInt(fields, 'plan_days'),
      planLabel: _readStr(fields, 'plan_label'),
      trialUsed: _readBool(fields, 'trial_used'),
      comment: _readStr(fields, 'comment'),
      expiryDate: _readStr(fields, 'expiry_date'),
      requestedAt: _readStr(fields, 'requested_at'),
      issuedAt: _readStr(fields, 'issued_at'),
      updatedAt: _readStr(fields, 'updated_at'),
    );
  }

  // -------------------- CLEAR SHOP HISTORY AUTHORIZATION (pos_clear_requests/{deviceId}) --------------------

  static Uri _clearReqUri(String projectId, String deviceId) {
    final norm = LicenseService.normalizeDeviceId(deviceId);
    return Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents/pos_clear_requests/${Uri.encodeComponent(norm)}',
    );
  }

  static Future<ClearHistoryRequestRecord?> fetchClearHistoryRequest({
    required String deviceId,
  }) async {
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (normId.isEmpty) return null;
    try {
      final projectId = await _resolveProjectId();
      final res = await http.get(_clearReqUri(projectId, normId)).timeout(_timeout);
      if (res.statusCode == 404 || res.statusCode >= 400) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return null;
      final fields = decoded['fields'];
      if (fields is! Map<String, dynamic>) return null;
      return ClearHistoryRequestRecord(
        deviceId: _readStr(fields, 'device_id').isNotEmpty
            ? _readStr(fields, 'device_id')
            : normId,
        phone: _readStr(fields, 'phone'),
        shopName: _readStr(fields, 'shop_name'),
        platform: _readStr(fields, 'platform'),
        reason: _readStr(fields, 'reason'),
        status: _readStr(fields, 'status').isNotEmpty
            ? _readStr(fields, 'status')
            : 'pending',
        requestedAt: _readStr(fields, 'requested_at'),
        resolvedAt: _readStr(fields, 'resolved_at'),
        updatedAt: _readStr(fields, 'updated_at'),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> submitClearHistoryRequest({
    required String deviceId,
    required String phone,
    required String shopName,
    String reason = '',
    String platform = 'android',
  }) async {
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (normId.isEmpty) throw StateError('Device ID is unavailable.');
    final projectId = await _resolveProjectId();
    final nowIso = DateTime.now().toIso8601String();
    final fields = <String, dynamic>{
      'device_id': _strVal(normId),
      'phone': _strVal(phone.trim()),
      'shop_name': _strVal(shopName.trim()),
      'platform': _strVal(platform),
      'reason': _strVal(reason.trim()),
      'status': _strVal('pending'),
      'requested_at': _strVal(nowIso),
      'resolved_at': _strVal(''),
      'updated_at': _strVal(nowIso),
    };
    final res = await http
        .patch(
          _clearReqUri(projectId, normId),
          headers: const {'Content-Type': 'application/json; charset=UTF-8'},
          body: jsonEncode({'fields': fields}),
        )
        .timeout(_timeout);
    if (res.statusCode >= 400) {
      throw StateError(
        'Could not send clear request to License Admin (HTTP ${res.statusCode}). Make sure pos_clear_requests rules are published.',
      );
    }
    AppLogService.instance.info(
      'ClearHistory',
      'Submitted Clear Shop History approval request to POS License',
      details: 'DeviceID: $normId | Shop: $shopName',
    );
  }

  static Future<void> markClearHistoryCompleted({
    required String deviceId,
    required ClearHistoryRequestRecord current,
  }) async {
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (normId.isEmpty) return;
    try {
      final projectId = await _resolveProjectId();
      final nowIso = DateTime.now().toIso8601String();
      final fields = <String, dynamic>{
        'device_id': _strVal(normId),
        'phone': _strVal(current.phone),
        'shop_name': _strVal(current.shopName),
        'platform': _strVal(current.platform.isNotEmpty ? current.platform : 'android'),
        'reason': _strVal(current.reason),
        'status': _strVal('completed'),
        'requested_at': _strVal(current.requestedAt),
        'resolved_at': _strVal(current.resolvedAt),
        'updated_at': _strVal(nowIso),
      };
      await http
          .patch(
            _clearReqUri(projectId, normId),
            headers: const {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode({'fields': fields}),
          )
          .timeout(_timeout);
    } catch (_) {}
  }
}

class ClearHistoryRequestRecord {
  final String deviceId;
  final String phone;
  final String shopName;
  final String platform;
  final String reason;
  final String status; // pending | approved | rejected | completed
  final String requestedAt;
  final String resolvedAt;
  final String updatedAt;

  const ClearHistoryRequestRecord({
    required this.deviceId,
    required this.phone,
    required this.shopName,
    this.platform = 'android',
    this.reason = '',
    this.status = 'pending',
    this.requestedAt = '',
    this.resolvedAt = '',
    this.updatedAt = '',
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
  bool get isCompleted => status == 'completed';
}
