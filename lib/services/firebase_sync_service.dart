import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import 'backup_service.dart';
import 'database_service.dart';
import 'settings_service.dart';

/// Syncs the local SQLite database & shop settings with Google Cloud Firestore.
///
/// Data is stored per phone account under:
/// `pos_accounts/{accountId}` (metadata + settings)
/// `pos_accounts/{accountId}/tables/{tableName}` (chunk manifest)
/// `pos_accounts/{accountId}/tables/{tableName}/chunks/chunk_{i}` (rows)
class FirebaseSyncService {
  final DatabaseService _db;
  final SettingsService _settingsService;

  static const int _rowsPerChunk = 250;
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
    'labor_payments',
  ];

  FirebaseSyncService(this._db, [SettingsService? settingsService])
      : _settingsService = settingsService ?? SettingsService();

  static Future<bool> ensureInitialized() async {
    if (Firebase.apps.isNotEmpty) return true;
    try {
      await Firebase.initializeApp();
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static String buildAccountId({
    required String phone,
    required String deviceId,
  }) {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isNotEmpty) {
      return 'phone_${digits.replaceAll('+', '')}';
    }
    final cleanDevice =
        deviceId.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9_-]'), '');
    return 'device_${cleanDevice.isNotEmpty ? cleanDevice : 'default'}';
  }

  Future<DateTime> syncToFirebase({
    required String phone,
    required String deviceId,
  }) async {
    final ready = await ensureInitialized();
    if (!ready) {
      throw StateError(
        'Firebase is not configured yet. Please add android/app/google-services.json and rebuild the app.',
      );
    }

    final firestore = FirebaseFirestore.instance;
    final accountId = buildAccountId(phone: phone, deviceId: deviceId);
    final accountRef = firestore.collection('pos_accounts').doc(accountId);

    final dbMap = await _db.exportDatabaseToMap();
    final settings = await _settingsService.loadSettings();
    final syncedAt = DateTime.now();

    await accountRef.set({
      'account_id': accountId,
      'phone': phone.trim(),
      'device_id': deviceId.trim().toUpperCase(),
      'app_version': '1.1.0',
      'schema_version': dbMap['schema_version'],
      'updated_at': syncedAt.toIso8601String(),
      'shop_settings': settings.toBackupMap(),
    }, SetOptions(merge: true));

    for (final table in _tables) {
      final rawRows = dbMap[table];
      final rows = rawRows is List
          ? rawRows
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];

      final tableRef = accountRef.collection('tables').doc(table);
      final chunksCol = tableRef.collection('chunks');

      final existingChunks = await chunksCol.get();
      final totalChunks =
          rows.isEmpty ? 0 : ((rows.length - 1) ~/ _rowsPerChunk) + 1;

      final batch = firestore.batch();
      batch.set(tableRef, {
        'table_name': table,
        'row_count': rows.length,
        'chunk_count': totalChunks,
        'updated_at': syncedAt.toIso8601String(),
      });

      for (int c = 0; c < totalChunks; c++) {
        final start = c * _rowsPerChunk;
        final end = (start + _rowsPerChunk).clamp(0, rows.length);
        batch.set(chunksCol.doc('chunk_$c'), {
          'index': c,
          'rows': rows.sublist(start, end),
        });
      }

      // Remove stale chunks if the table shrunk since last sync
      for (final oldDoc in existingChunks.docs) {
        final idx = int.tryParse(oldDoc.id.replaceFirst('chunk_', '')) ?? -1;
        if (idx >= totalChunks) {
          batch.delete(oldDoc.reference);
        }
      }

      await batch.commit();
    }

    return syncedAt;
  }

  Future<DateTime?> restoreFromFirebase({
    required String phone,
    required String deviceId,
  }) async {
    final ready = await ensureInitialized();
    if (!ready) {
      throw StateError(
        'Firebase is not configured yet. Please add android/app/google-services.json and rebuild the app.',
      );
    }

    final firestore = FirebaseFirestore.instance;
    final accountId = buildAccountId(phone: phone, deviceId: deviceId);
    final accountRef = firestore.collection('pos_accounts').doc(accountId);
    final accountSnap = await accountRef.get();

    if (!accountSnap.exists || accountSnap.data() == null) {
      throw StateError(
        'No Firebase cloud database backup found for this account ($accountId).',
      );
    }

    final accountData = accountSnap.data()!;
    final assembled = <String, dynamic>{
      'schema_version': accountData['schema_version'] ?? 4,
      'exported_at': accountData['updated_at'] ?? DateTime.now().toIso8601String(),
    };

    if (accountData['shop_settings'] is Map) {
      assembled['shop_settings'] =
          Map<String, dynamic>.from(accountData['shop_settings'] as Map);
    }

    for (final table in _tables) {
      final tableRef = accountRef.collection('tables').doc(table);
      final chunksSnap =
          await tableRef.collection('chunks').orderBy('index').get();
      final rows = <Map<String, dynamic>>[];
      for (final doc in chunksSnap.docs) {
        final rawRows = doc.data()['rows'];
        if (rawRows is List) {
          for (final r in rawRows) {
            if (r is Map) {
              rows.add(Map<String, dynamic>.from(r));
            }
          }
        }
      }
      assembled[table] = rows;
    }

    await BackupService(_db, _settingsService).restoreFullBackupMap(assembled);

    final updatedAtStr = accountData['updated_at'] as String?;
    return updatedAtStr != null ? DateTime.tryParse(updatedAtStr) : null;
  }
}
