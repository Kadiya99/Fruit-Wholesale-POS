import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_log_service.dart';
import 'backup_service.dart';
import 'database_service.dart';
import 'google_drive_backup_service.dart';
import 'settings_service.dart';

class FirebaseRuntimeConfig {
  final String apiKey;
  final String appId;
  final String messagingSenderId;
  final String projectId;
  final String? storageBucket;

  const FirebaseRuntimeConfig({
    required this.apiKey,
    required this.appId,
    required this.messagingSenderId,
    required this.projectId,
    this.storageBucket,
  });

  FirebaseOptions toFirebaseOptions() => FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: messagingSenderId,
        projectId: projectId,
        storageBucket: storageBucket,
      );

  Map<String, dynamic> toJson() => {
        'api_key': apiKey,
        'app_id': appId,
        'messaging_sender_id': messagingSenderId,
        'project_id': projectId,
        if (storageBucket != null && storageBucket!.isNotEmpty)
          'storage_bucket': storageBucket,
      };

  factory FirebaseRuntimeConfig.fromJson(Map<String, dynamic> map) {
    return FirebaseRuntimeConfig(
      apiKey: (map['api_key'] as String?) ?? '',
      appId: (map['app_id'] as String?) ?? '',
      messagingSenderId: (map['messaging_sender_id'] as String?) ?? '',
      projectId: (map['project_id'] as String?) ?? '',
      storageBucket: map['storage_bucket'] as String?,
    );
  }

  bool get isValid =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      messagingSenderId.isNotEmpty &&
      projectId.isNotEmpty;
}

/// Syncs the local SQLite database & shop settings with Google Cloud Firestore.
///
/// Each customer is authenticated via Firebase Google Auth (`FirebaseAuth.currentUser.uid`)
/// and strictly isolated under `pos_accounts/{uid}` so no two customers can ever
/// read, overwrite, or collide with each other's backups.
class FirebaseSyncService {
  final DatabaseService _db;
  final SettingsService _settingsService;

  static const String _kRuntimeConfigKey = 'firebase_runtime_config_json';
  static const String _androidPackageName = 'com.fruitpos.fruit_wholesale_pos';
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
    'old_credit_entries',
    'labor_payments',
    'non_stock_bills',
  ];

  FirebaseSyncService(this._db, [SettingsService? settingsService])
      : _settingsService = settingsService ?? SettingsService();

  static String? get activeProjectId {
    if (Firebase.apps.isEmpty) return null;
    return Firebase.apps.first.options.projectId;
  }

  static User? get currentAuthUser {
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAuth.instance.currentUser;
  }

  static String buildUserAccountPath(String uid) => 'pos_accounts/$uid';

  /// Parses an Android `google-services.json` downloaded from Firebase Console.
  static FirebaseRuntimeConfig parseGoogleServicesJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid google-services.json file.');
    }

    final projectInfo = decoded['project_info'];
    if (projectInfo is! Map) {
      throw const FormatException(
        'Missing project_info in google-services.json.',
      );
    }

    final projectId = (projectInfo['project_id'] ?? '').toString().trim();
    final projectNumber =
        (projectInfo['project_number'] ?? '').toString().trim();
    final storageBucket =
        (projectInfo['storage_bucket'] ?? '').toString().trim();

    final clients = decoded['client'];
    if (clients is! List || clients.isEmpty) {
      throw const FormatException(
        'No Android app client found in google-services.json.',
      );
    }

    Map? selectedClient;
    for (final c in clients) {
      if (c is Map) {
        final info = c['client_info'];
        final androidInfo =
            info is Map ? info['android_client_info'] : null;
        final pkg = androidInfo is Map ? androidInfo['package_name'] : null;
        if (pkg == _androidPackageName) {
          selectedClient = c;
          break;
        }
      }
    }
    selectedClient ??= clients.firstWhere(
      (c) => c is Map,
      orElse: () => null,
    ) as Map?;

    if (selectedClient == null) {
      throw const FormatException(
        'Could not read client info from google-services.json.',
      );
    }

    final clientInfo = selectedClient['client_info'];
    final appId = clientInfo is Map
        ? (clientInfo['mobilesdk_app_id'] ?? '').toString().trim()
        : '';

    final apiKeys = selectedClient['api_key'];
    String apiKey = '';
    if (apiKeys is List && apiKeys.isNotEmpty && apiKeys.first is Map) {
      apiKey = ((apiKeys.first as Map)['current_key'] ?? '').toString().trim();
    }

    final config = FirebaseRuntimeConfig(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: projectNumber,
      projectId: projectId,
      storageBucket: storageBucket.isNotEmpty ? storageBucket : null,
    );

    if (!config.isValid) {
      throw const FormatException(
        'google-services.json is missing required Firebase fields (api_key, mobilesdk_app_id, project_id, or project_number).',
      );
    }

    return config;
  }

  static Future<FirebaseRuntimeConfig?> loadSavedRuntimeConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kRuntimeConfigKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final cfg = FirebaseRuntimeConfig.fromJson(decoded);
      return cfg.isValid ? cfg : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveRuntimeConfig(FirebaseRuntimeConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRuntimeConfigKey, jsonEncode(config.toJson()));
  }

  /// Lets the user pick `google-services.json` directly on their phone and
  /// initializes Firebase immediately without rebuilding the APK.
  static Future<FirebaseRuntimeConfig?>
      pickAndConfigureGoogleServicesJson() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) {
      return null;
    }

    final raw = await File(result.files.single.path!).readAsString(
      encoding: utf8,
    );
    final config = parseGoogleServicesJson(raw);
    await saveRuntimeConfig(config);

    if (Firebase.apps.isNotEmpty) {
      try {
        await Firebase.apps.first.delete();
      } catch (_) {}
    }
    await Firebase.initializeApp(options: config.toFirebaseOptions());
    AppLogService.instance.info(
      'Firebase',
      'Imported google-services.json successfully',
      details: 'Project: ${config.projectId} | AppID: ${config.appId}',
    );
    return config;
  }

  static Future<bool> ensureInitialized() async {
    if (Firebase.apps.isNotEmpty) return true;

    // 1. Try saved runtime config imported via Settings
    final savedConfig = await loadSavedRuntimeConfig();
    if (savedConfig != null) {
      try {
        await Firebase.initializeApp(options: savedConfig.toFirebaseOptions());
        return Firebase.apps.isNotEmpty;
      } catch (_) {
        // Fall through to default native initialization
      }
    }

    // 2. Try native bundled google-services.json
    try {
      await Firebase.initializeApp();
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Ensures the current customer is authenticated with Firebase Auth via
  /// Google Sign-In so Firestore Security Rules strictly isolate their data
  /// under `pos_accounts/{uid}`.
  static Future<User> ensureAuthenticatedUser({bool interactive = true}) async {
    final ready = await ensureInitialized();
    if (!ready) {
      throw StateError(
        'Firebase is not configured yet. Tap "Import JSON" below (or bundle android/app/google-services.json).',
      );
    }

    final existing = FirebaseAuth.instance.currentUser;
    if (existing != null) {
      return existing;
    }

    final googleAccount = await GoogleDriveBackupService.ensureGoogleAccount(
      interactive: interactive,
    );
    if (googleAccount == null) {
      throw StateError(
        'Please sign in with your Google Account to isolate and sync your private cloud backup.',
      );
    }

    final googleAuth = await googleAccount.authentication;
    if (googleAuth.accessToken == null && googleAuth.idToken == null) {
      throw StateError(
        'Google Sign-In did not return authentication tokens. Verify your APK SHA-1 and Google Sign-In provider in Firebase Console.',
      );
    }

    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    try {
      final userCred =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final user = userCred.user;
      if (user == null) {
        throw StateError('Firebase Google Authentication returned no user.');
      }
      AppLogService.instance.info(
        'FirebaseAuth',
        'Authenticated with Firebase Google Auth',
        details: 'UID: ${user.uid} | Email: ${user.email ?? '-'}',
      );
      return user;
    } catch (e, st) {
      AppLogService.instance.error(
        'FirebaseAuth',
        'Firebase Google Auth sign-in failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<DateTime> syncToFirebase({
    required String phone,
    required String deviceId,
    bool interactiveAuth = true,
  }) async {
    final ready = await ensureInitialized();
    if (!ready) {
      AppLogService.instance.error(
        'Firebase',
        'Sync blocked: Firebase is not configured',
      );
      throw StateError(
        'Firebase is not configured yet. Tap "Import JSON" below (or place google-services.json in android/app/ and rebuild).',
      );
    }

    final user = await ensureAuthenticatedUser(interactive: interactiveAuth);
    final uid = user.uid;
    final firestore = FirebaseFirestore.instance;

    AppLogService.instance.info(
      'Firebase',
      'Starting private Firestore sync',
      details:
          'UID: $uid | Email: ${user.email ?? '-'} | Project: $activeProjectId',
    );
    try {
      final accountRef = firestore.collection('pos_accounts').doc(uid);

      final dbMap = await _db.exportDatabaseToMap();
      final settings = await _settingsService.loadSettings();
      final syncedAt = DateTime.now();

      await accountRef.set({
        'uid': uid,
        'email': user.email ?? '',
        'phone': phone.trim(),
        'device_id': deviceId.trim().toUpperCase(),
        'app_version': '1.2.5',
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

      AppLogService.instance.info(
        'Firebase',
        'Private Firestore sync completed',
        details: 'UID: $uid',
      );
      return syncedAt;
    } catch (e, st) {
      AppLogService.instance.error(
        'Firebase',
        'Sync to Firestore failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<DateTime?> restoreFromFirebase({
    required String phone,
    required String deviceId,
    bool interactiveAuth = true,
  }) async {
    final ready = await ensureInitialized();
    if (!ready) {
      AppLogService.instance.error(
        'Firebase',
        'Restore blocked: Firebase is not configured',
      );
      throw StateError(
        'Firebase is not configured yet. Tap "Import JSON" below (or place google-services.json in android/app/ and rebuild).',
      );
    }

    final user = await ensureAuthenticatedUser(interactive: interactiveAuth);
    final uid = user.uid;
    final firestore = FirebaseFirestore.instance;

    AppLogService.instance.info(
      'Firebase',
      'Starting private restore from Firestore',
      details: 'UID: $uid | Email: ${user.email ?? '-'}',
    );
    try {
      final accountRef = firestore.collection('pos_accounts').doc(uid);
      final accountSnap = await accountRef.get();

      if (!accountSnap.exists || accountSnap.data() == null) {
        throw StateError(
          'No Firebase cloud database backup found for ${user.email ?? uid}.',
        );
      }

      final accountData = accountSnap.data()!;
      final assembled = <String, dynamic>{
        'schema_version': accountData['schema_version'] ?? 4,
        'exported_at':
            accountData['updated_at'] ?? DateTime.now().toIso8601String(),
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

      AppLogService.instance.info(
        'Firebase',
        'Private restore from Firestore completed',
        details: 'UID: $uid',
      );
      final updatedAtStr = accountData['updated_at'] as String?;
      return updatedAtStr != null ? DateTime.tryParse(updatedAtStr) : null;
    } catch (e, st) {
      AppLogService.instance.error(
        'Firebase',
        'Restore from Firestore failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }
}
