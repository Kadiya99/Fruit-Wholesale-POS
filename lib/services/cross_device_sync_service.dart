import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'app_log_service.dart';
import 'backup_service.dart';
import 'database_service.dart';
import 'firebase_license_service.dart';
import 'firebase_sync_service.dart';
import 'license_service.dart';
import 'settings_service.dart';

class LinkedSyncDevice {
  final String deviceId;
  final String platform; // android | windows
  final bool isMain;
  final String lastSeen;

  const LinkedSyncDevice({
    required this.deviceId,
    required this.platform,
    required this.isMain,
    required this.lastSeen,
  });
}

class CrossDeviceRoomInfo {
  final String phoneNormalized;
  final String mainDeviceId;
  final String mainDevicePlatform;
  final String updatedAt;
  final String updatedByDeviceId;
  final String updatedByPlatform;
  final List<LinkedSyncDevice> linkedDevices;

  const CrossDeviceRoomInfo({
    required this.phoneNormalized,
    required this.mainDeviceId,
    required this.mainDevicePlatform,
    required this.updatedAt,
    required this.updatedByDeviceId,
    required this.updatedByPlatform,
    required this.linkedDevices,
  });
}

class CrossDeviceSyncOutcome {
  final String action; // pushed | pulled | up_to_date
  final bool isMainDevice;
  final String syncedAt;
  final CrossDeviceRoomInfo? roomInfo;

  const CrossDeviceSyncOutcome({
    required this.action,
    required this.isMainDevice,
    required this.syncedAt,
    this.roomInfo,
  });
}

/// Cross-device database synchronization for devices logged in with the same
/// phone number (2 Android, 2 Windows, or 1 Android + 1 Windows).
///
/// Uses Cloud Firestore REST v1 under `pos_phone_sync/{phoneNormalized}` with the
/// exact same 10-table chunked JSON schema across Android and Windows.
class CrossDeviceSyncService {
  static const int _rowsPerChunk = 250;
  static const Duration _timeout = Duration(seconds: 15);
  static const List<String> _tables = [
    'fruit_catalog',
    'vendors',
    'fruit_batches',
    'customers',
    'sales',
    'vendor_settlements',
    'sale_items',
    'sale_returns',
    'credit_payments',
    'old_credit_entries',
    'labor_payments',
    'non_stock_bills',
  ];

  final DatabaseService _db;
  final SettingsService _settingsService;

  CrossDeviceSyncService(this._db, [SettingsService? settingsService])
      : _settingsService = settingsService ?? SettingsService();

  static String normalizePhoneKey(String phone) =>
      FirebaseLicenseService.normalizePhoneDigits(phone);

  static Future<String> _resolveProjectId() async {
    final active = FirebaseSyncService.activeProjectId;
    if (active != null && active.trim().isNotEmpty) return active.trim();
    final saved = await FirebaseSyncService.loadSavedRuntimeConfig();
    if (saved != null && saved.projectId.trim().isNotEmpty) {
      return saved.projectId.trim();
    }
    return FirebaseLicenseService.defaultProjectId;
  }

  static String _roomBaseUrl(String projectId, String phoneKey) =>
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents/pos_phone_sync/${Uri.encodeComponent(phoneKey)}';

  Future<({String uid, String token})> _requireAuth() async {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {
      user = null;
    }
    if (user == null) {
      throw StateError(
        'Please connect your Google/Firebase account in Settings -> Online Backups first to use Cross-Device Sync.',
      );
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Firebase session expired. Please reconnect your Google account in Settings.');
    }
    return (uid: user.uid, token: token);
  }

  /// Fetches lightweight metadata (main device, updated_at, linked devices) for [phone].
  Future<CrossDeviceRoomInfo?> fetchRoomInfo({required String phone}) async {
    final phoneKey = normalizePhoneKey(phone);
    if (phoneKey.isEmpty) return null;
    final auth = await _requireAuth();
    final projectId = await _resolveProjectId();
    final doc = await _getFirestoreDoc(_roomBaseUrl(projectId, phoneKey), auth.token);
    if (doc == null) return null;
    return _parseRoomInfo(doc, phoneKey);
  }

  /// Registers [deviceId] in `linked_devices` and either claims Main Device or
  /// pulls the Main Device's database when joining an existing phone sync room.
  Future<CrossDeviceSyncOutcome> enableAndSync({
    required String phone,
    required String deviceId,
    bool forceClaimMain = false,
  }) async {
    final phoneKey = normalizePhoneKey(phone);
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (phoneKey.isEmpty) {
      throw StateError('Sign in with a valid phone number first.');
    }

    final existing = await fetchRoomInfo(phone: phone);
    if (forceClaimMain ||
        existing == null ||
        existing.mainDeviceId.isEmpty ||
        existing.mainDeviceId == normId) {
      return pushSnapshot(
        phone: phone,
        deviceId: normId,
        claimMainDevice: true,
      );
    }

    // Another device is already the Main Device -> register as Secondary and pull its DB.
    return pullSnapshot(
      phone: phone,
      deviceId: normId,
    );
  }

  /// Smart bidirectional sync:
  /// - If no cloud room exists -> becomes Main Device & pushes local DB.
  /// - If another device pushed a newer snapshot -> pulls it into this device.
  /// - Otherwise (unless [pullOnlyIfNewer] is true) -> pushes local DB.
  Future<CrossDeviceSyncOutcome> smartSync({
    required String phone,
    required String deviceId,
    required bool currentIsMain,
    required String lastSyncedAt,
    bool pullOnlyIfNewer = false,
  }) async {
    final phoneKey = normalizePhoneKey(phone);
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (phoneKey.isEmpty) {
      throw StateError('Sign in with a valid phone number first.');
    }

    final remote = await fetchRoomInfo(phone: phone);
    if (remote == null) {
      if (pullOnlyIfNewer) {
        return CrossDeviceSyncOutcome(
          action: 'up_to_date',
          isMainDevice: currentIsMain,
          syncedAt: lastSyncedAt,
          roomInfo: null,
        );
      }
      return pushSnapshot(
        phone: phone,
        deviceId: normId,
        claimMainDevice: true,
      );
    }

    final isStillMain = remote.mainDeviceId.isEmpty ||
        remote.mainDeviceId == normId;
    final remoteUpdatedByOther =
        remote.updatedByDeviceId.isNotEmpty &&
            remote.updatedByDeviceId != normId;
    final remoteIsNewer = _isRemoteNewer(remote.updatedAt, lastSyncedAt);

    if (remoteUpdatedByOther && remoteIsNewer) {
      return pullSnapshot(phone: phone, deviceId: normId);
    }

    if (pullOnlyIfNewer) {
      return CrossDeviceSyncOutcome(
        action: 'up_to_date',
        isMainDevice: isStillMain,
        syncedAt: lastSyncedAt,
        roomInfo: remote,
      );
    }

    return pushSnapshot(
      phone: phone,
      deviceId: normId,
      claimMainDevice: isStillMain && currentIsMain,
    );
  }

  /// Pushes this device's full database to `pos_phone_sync/{phoneNormalized}`.
  Future<CrossDeviceSyncOutcome> pushSnapshot({
    required String phone,
    required String deviceId,
    required bool claimMainDevice,
  }) async {
    final phoneKey = normalizePhoneKey(phone);
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (phoneKey.isEmpty) {
      throw StateError('Sign in with a valid phone number first.');
    }

    final auth = await _requireAuth();
    final projectId = await _resolveProjectId();
    final baseUrl = _roomBaseUrl(projectId, phoneKey);
    final existingDoc = await _getFirestoreDoc(baseUrl, auth.token);
    final existingInfo =
        existingDoc != null ? _parseRoomInfo(existingDoc, phoneKey) : null;

    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final effectiveMainId = claimMainDevice ||
            existingInfo == null ||
            existingInfo.mainDeviceId.isEmpty
        ? normId
        : existingInfo.mainDeviceId;
    final effectiveMainPlatform = effectiveMainId == normId
        ? 'android'
        : (existingInfo?.mainDevicePlatform.isNotEmpty == true
            ? existingInfo!.mainDevicePlatform
            : 'android');

    final linkedMap = _mergeLinkedDevices(
      existingDoc?['linked_devices'],
      thisDeviceId: normId,
      thisPlatform: 'android',
      mainDeviceId: effectiveMainId,
      nowUtc: nowUtc,
    );

    final dbMap = await _db.exportDatabaseToMap();
    final settings = await _settingsService.loadSettings();

    final rootPayload = <String, dynamic>{
      'owner_uid': auth.uid,
      'phone': phone.trim(),
      'phone_normalized': phoneKey,
      'main_device_id': effectiveMainId,
      'main_device_platform': effectiveMainPlatform,
      'updated_at': nowUtc,
      'updated_by_device_id': normId,
      'updated_by_platform': 'android',
      'app_version': '1.2.5',
      'schema_version': dbMap['schema_version'] ?? 6,
      'shop_settings': settings.toBackupMap(),
      'linked_devices': linkedMap,
    };

    await _patchFirestoreDoc(baseUrl, rootPayload, auth.token);

    for (final table in _tables) {
      final rawRows = dbMap[table];
      final rows = rawRows is List
          ? rawRows
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      final totalChunks =
          rows.isEmpty ? 0 : ((rows.length - 1) ~/ _rowsPerChunk) + 1;
      final tableUrl = '$baseUrl/tables/$table';

      await _patchFirestoreDoc(tableUrl, {
        'table_name': table,
        'row_count': rows.length,
        'chunk_count': totalChunks,
        'updated_at': nowUtc,
      }, auth.token);

      for (int c = 0; c < totalChunks; c++) {
        final start = c * _rowsPerChunk;
        final end = (start + _rowsPerChunk).clamp(0, rows.length);
        await _patchFirestoreDoc('$tableUrl/chunks/chunk_$c', {
          'index': c,
          'rows': rows.sublist(start, end),
        }, auth.token);
      }

      // Clean stale chunks if table shrunk
      final existingChunkIds = await _listChunkIds('$tableUrl/chunks', auth.token);
      for (final cid in existingChunkIds) {
        if (cid.startsWith('chunk_')) {
          final idx = int.tryParse(cid.substring('chunk_'.length)) ?? -1;
          if (idx >= totalChunks) {
            await _deleteFirestoreDoc('$tableUrl/chunks/$cid', auth.token);
          }
        }
      }
    }

    final roomInfo = _parseRoomInfo(rootPayload, phoneKey);
    AppLogService.instance.info(
      'CrossSync',
      'Pushed cross-device database snapshot',
      details:
          'Phone: $phoneKey | Main: ${effectiveMainId == normId} | Devices: ${roomInfo.linkedDevices.length}',
    );
    return CrossDeviceSyncOutcome(
      action: 'pushed',
      isMainDevice: effectiveMainId == normId,
      syncedAt: nowUtc,
      roomInfo: roomInfo,
    );
  }

  /// Pulls the latest shared database from `pos_phone_sync/{phoneNormalized}` and
  /// registers this device in `linked_devices`.
  Future<CrossDeviceSyncOutcome> pullSnapshot({
    required String phone,
    required String deviceId,
  }) async {
    final phoneKey = normalizePhoneKey(phone);
    final normId = LicenseService.normalizeDeviceId(deviceId);
    if (phoneKey.isEmpty) {
      throw StateError('Sign in with a valid phone number first.');
    }

    final auth = await _requireAuth();
    final projectId = await _resolveProjectId();
    final baseUrl = _roomBaseUrl(projectId, phoneKey);
    final accountData = await _getFirestoreDoc(baseUrl, auth.token);
    if (accountData == null) {
      throw StateError(
        'No shared cross-device database found yet for phone $phone.',
      );
    }

    final remoteUpdatedAt =
        (accountData['updated_at'] as String?) ??
            DateTime.now().toUtc().toIso8601String();
    final assembled = <String, dynamic>{
      'schema_version': accountData['schema_version'] ?? 6,
      'exported_at': remoteUpdatedAt,
    };
    if (accountData['shop_settings'] is Map) {
      assembled['shop_settings'] =
          Map<String, dynamic>.from(accountData['shop_settings'] as Map);
    }

    for (final table in _tables) {
      final chunkDocs = await _listFirestoreDocs('$baseUrl/tables/$table/chunks', auth.token);
      chunkDocs.sort(
        (a, b) => ((a['index'] as num?)?.toInt() ?? 0)
            .compareTo((b['index'] as num?)?.toInt() ?? 0),
      );
      final rows = <Map<String, dynamic>>[];
      for (final cd in chunkDocs) {
        final rawRows = cd['rows'];
        if (rawRows is List) {
          for (final r in rawRows) {
            if (r is Map) rows.add(Map<String, dynamic>.from(r));
          }
        }
      }
      assembled[table] = rows;
    }

    await BackupService(_db, _settingsService).restoreFullBackupMap(
      assembled,
      preserveLocalHardware: true,
    );

    // Register this device in linked_devices without overwriting updated_at/main_device_id
    final roomInfo = _parseRoomInfo(accountData, phoneKey);
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final updatedLinked = _mergeLinkedDevices(
      accountData['linked_devices'],
      thisDeviceId: normId,
      thisPlatform: 'android',
      mainDeviceId: roomInfo.mainDeviceId,
      nowUtc: nowUtc,
    );
    try {
      await _patchFirestoreDoc(
        '$baseUrl?updateMask.fieldPaths=linked_devices',
        {'linked_devices': updatedLinked},
        auth.token,
      );
    } catch (_) {}

    final refreshedInfo = CrossDeviceRoomInfo(
      phoneNormalized: phoneKey,
      mainDeviceId: roomInfo.mainDeviceId,
      mainDevicePlatform: roomInfo.mainDevicePlatform,
      updatedAt: remoteUpdatedAt,
      updatedByDeviceId: roomInfo.updatedByDeviceId,
      updatedByPlatform: roomInfo.updatedByPlatform,
      linkedDevices: _parseLinkedDevices(updatedLinked, roomInfo.mainDeviceId),
    );

    AppLogService.instance.info(
      'CrossSync',
      'Pulled cross-device database snapshot',
      details:
          'Phone: $phoneKey | Main: ${roomInfo.mainDeviceId} | Snapshot: $remoteUpdatedAt',
    );
    return CrossDeviceSyncOutcome(
      action: 'pulled',
      isMainDevice: roomInfo.mainDeviceId == normId,
      syncedAt: remoteUpdatedAt,
      roomInfo: refreshedInfo,
    );
  }

  static bool _isRemoteNewer(String remoteIso, String localIso) {
    if (remoteIso.trim().isEmpty) return false;
    if (localIso.trim().isEmpty) return true;
    final r = DateTime.tryParse(remoteIso.trim());
    final l = DateTime.tryParse(localIso.trim());
    if (r == null || l == null) {
      return remoteIso.trim().compareTo(localIso.trim()) > 0;
    }
    return r.toUtc().isAfter(l.toUtc().add(const Duration(seconds: 1)));
  }

  static Map<String, dynamic> _mergeLinkedDevices(
    dynamic existingRaw, {
    required String thisDeviceId,
    required String thisPlatform,
    required String mainDeviceId,
    required String nowUtc,
  }) {
    final merged = <String, dynamic>{};
    if (existingRaw is Map) {
      existingRaw.forEach((k, v) {
        if (v is Map) {
          final id = k.toString();
          final copy = Map<String, dynamic>.from(v);
          copy['is_main'] = id == mainDeviceId;
          merged[id] = copy;
        }
      });
    }
    merged[thisDeviceId] = {
      'device_id': thisDeviceId,
      'platform': thisPlatform,
      'is_main': thisDeviceId == mainDeviceId,
      'last_seen': nowUtc,
    };
    return merged;
  }

  static List<LinkedSyncDevice> _parseLinkedDevices(
    dynamic raw,
    String mainDeviceId,
  ) {
    final list = <LinkedSyncDevice>[];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is Map) {
          final id = (v['device_id'] ?? k).toString();
          list.add(LinkedSyncDevice(
            deviceId: id,
            platform: (v['platform'] ?? 'unknown').toString(),
            isMain: id == mainDeviceId || v['is_main'] == true,
            lastSeen: (v['last_seen'] ?? '').toString(),
          ));
        }
      });
    }
    list.sort((a, b) {
      if (a.isMain != b.isMain) return a.isMain ? -1 : 1;
      return b.lastSeen.compareTo(a.lastSeen);
    });
    return list;
  }

  static CrossDeviceRoomInfo _parseRoomInfo(
    Map<String, dynamic> doc,
    String phoneKey,
  ) {
    final mainId = (doc['main_device_id'] ?? '').toString().trim().toUpperCase();
    return CrossDeviceRoomInfo(
      phoneNormalized: phoneKey,
      mainDeviceId: mainId,
      mainDevicePlatform: (doc['main_device_platform'] ?? '').toString(),
      updatedAt: (doc['updated_at'] ?? '').toString(),
      updatedByDeviceId:
          (doc['updated_by_device_id'] ?? '').toString().trim().toUpperCase(),
      updatedByPlatform: (doc['updated_by_platform'] ?? '').toString(),
      linkedDevices: _parseLinkedDevices(doc['linked_devices'], mainId),
    );
  }

  // -------------------- FIRESTORE REST HELPERS --------------------

  Map<String, String> _authHeaders(String token, {bool jsonBody = false}) => {
        'Authorization': 'Bearer $token',
        if (jsonBody) 'Content-Type': 'application/json; charset=UTF-8',
      };

  Future<Map<String, dynamic>?> _getFirestoreDoc(
    String url,
    String token,
  ) async {
    final res = await http
        .get(Uri.parse(url), headers: _authHeaders(token))
        .timeout(_timeout);
    if (res.statusCode == 404) return null;
    if (res.statusCode == 403) {
      throw StateError(
        'Firestore permission denied (403) for cross-device sync. Ensure both devices use the same Google account and publish firestore.rules in Firebase Console.',
      );
    }
    if (res.statusCode >= 400) {
      throw StateError('Firestore error (${res.statusCode}): ${res.body}');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) return null;
    final fields = decoded['fields'];
    if (fields is! Map) return <String, dynamic>{};
    return _fromFirestoreFields(Map<String, dynamic>.from(fields));
  }

  Future<void> _patchFirestoreDoc(
    String url,
    Map<String, dynamic> data,
    String token,
  ) async {
    final body = jsonEncode({'fields': _toFirestoreFields(data)});
    final res = await http
        .patch(
          Uri.parse(url),
          headers: _authHeaders(token, jsonBody: true),
          body: body,
        )
        .timeout(_timeout);
    if (res.statusCode == 403) {
      throw StateError(
        'Firestore permission denied (403) for cross-device sync. Ensure both devices use the same Google account and publish firestore.rules in Firebase Console.',
      );
    }
    if (res.statusCode >= 400) {
      throw StateError('Firestore write error (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> _deleteFirestoreDoc(String url, String token) async {
    try {
      await http
          .delete(Uri.parse(url), headers: _authHeaders(token))
          .timeout(_timeout);
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _listFirestoreDocs(
    String colUrl,
    String token,
  ) async {
    final out = <Map<String, dynamic>>[];
    String? pageToken;
    do {
      final url =
          '$colUrl?pageSize=200${pageToken != null ? '&pageToken=${Uri.encodeQueryComponent(pageToken)}' : ''}';
      final res = await http
          .get(Uri.parse(url), headers: _authHeaders(token))
          .timeout(_timeout);
      if (res.statusCode == 404) break;
      if (res.statusCode == 403) {
        throw StateError(
          'Firestore permission denied (403) for cross-device sync. Publish firestore.rules in Firebase Console.',
        );
      }
      if (res.statusCode >= 400) {
        throw StateError('Firestore list error (${res.statusCode}): ${res.body}');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final docs = decoded['documents'];
        if (docs is List) {
          for (final d in docs) {
            if (d is Map && d['fields'] is Map) {
              out.add(
                _fromFirestoreFields(
                  Map<String, dynamic>.from(d['fields'] as Map),
                ),
              );
            }
          }
        }
        final next = (decoded['nextPageToken'] as String?) ?? '';
        pageToken = next.isNotEmpty ? next : null;
      } else {
        pageToken = null;
      }
    } while (pageToken != null);
    return out;
  }

  Future<List<String>> _listChunkIds(String colUrl, String token) async {
    final ids = <String>[];
    try {
      final res = await http
          .get(
            Uri.parse('$colUrl?pageSize=200&mask.fieldPaths=index'),
            headers: _authHeaders(token),
          )
          .timeout(_timeout);
      if (res.statusCode != 200) return ids;
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic> && decoded['documents'] is List) {
        for (final d in decoded['documents'] as List) {
          if (d is Map && d['name'] is String) {
            final full = d['name'] as String;
            final slash = full.lastIndexOf('/');
            if (slash >= 0 && slash + 1 < full.length) {
              ids.add(full.substring(slash + 1));
            }
          }
        }
      }
    } catch (_) {}
    return ids;
  }

  static Map<String, dynamic> _toFirestoreFields(Map<String, dynamic> map) {
    final out = <String, dynamic>{};
    map.forEach((k, v) {
      out[k] = _toFirestoreValue(v);
    });
    return out;
  }

  static Map<String, dynamic> _toFirestoreValue(dynamic v) {
    if (v == null) return const {'nullValue': null};
    if (v is bool) return {'booleanValue': v};
    if (v is int) return {'integerValue': v.toString()};
    if (v is double) {
      return v.isNaN || v.isInfinite
          ? const {'doubleValue': 0.0}
          : {'doubleValue': v};
    }
    if (v is String) return {'stringValue': v};
    if (v is List) {
      return {
        'arrayValue': {
          'values': v.map(_toFirestoreValue).toList(),
        },
      };
    }
    if (v is Map) {
      final nested = <String, dynamic>{};
      v.forEach((k, val) {
        nested[k.toString()] = _toFirestoreValue(val);
      });
      return {
        'mapValue': {'fields': nested},
      };
    }
    return {'stringValue': v.toString()};
  }

  static Map<String, dynamic> _fromFirestoreFields(
    Map<String, dynamic> fields,
  ) {
    final out = <String, dynamic>{};
    fields.forEach((k, v) {
      if (v is Map) {
        out[k] = _fromFirestoreValue(Map<String, dynamic>.from(v));
      }
    });
    return out;
  }

  static dynamic _fromFirestoreValue(Map<String, dynamic> val) {
    if (val.containsKey('nullValue')) return null;
    if (val.containsKey('stringValue')) return val['stringValue'];
    if (val.containsKey('booleanValue')) return val['booleanValue'] == true;
    if (val.containsKey('integerValue')) {
      return int.tryParse(val['integerValue'].toString()) ?? 0;
    }
    if (val.containsKey('doubleValue')) {
      final raw = val['doubleValue'];
      return raw is num ? raw.toDouble() : (double.tryParse('$raw') ?? 0.0);
    }
    if (val.containsKey('arrayValue')) {
      final arr = val['arrayValue'];
      if (arr is Map && arr['values'] is List) {
        return (arr['values'] as List)
            .whereType<Map>()
            .map((e) => _fromFirestoreValue(Map<String, dynamic>.from(e)))
            .toList();
      }
      return <dynamic>[];
    }
    if (val.containsKey('mapValue')) {
      final mp = val['mapValue'];
      if (mp is Map && mp['fields'] is Map) {
        return _fromFirestoreFields(
          Map<String, dynamic>.from(mp['fields'] as Map),
        );
      }
      return <String, dynamic>{};
    }
    return null;
  }
}
