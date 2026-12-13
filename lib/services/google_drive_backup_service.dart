import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'app_log_service.dart';
import 'backup_service.dart';
import 'database_service.dart';
import 'settings_service.dart';

class DriveBackupFile {
  final String id;
  final String name;
  final DateTime? modifiedTime;
  final int? sizeBytes;

  const DriveBackupFile({
    required this.id,
    required this.name,
    this.modifiedTime,
    this.sizeBytes,
  });
}

class _GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner;

  _GoogleAuthClient(this._headers) : _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}

/// Google Drive Cloud Backup & Restore service (Full Access feature).
/// Shares a single Google Sign-In session with Firebase Authentication so each
/// customer's Drive backups and Firestore database are strictly isolated to
/// their own Google account.
class GoogleDriveBackupService {
  static const String backupFolderName = 'Fruit Wholesale POS Backups';

  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>[
      'email',
      drive.DriveApi.driveFileScope,
    ],
  );

  final DatabaseService _db;
  final SettingsService _settingsService;

  GoogleDriveBackupService(this._db, [SettingsService? settingsService])
      : _settingsService = settingsService ?? SettingsService();

  static GoogleSignInAccount? get sharedCurrentUser =>
      _googleSignIn.currentUser;

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

  static Future<GoogleSignInAccount?> ensureGoogleAccount({
    bool interactive = true,
  }) async {
    GoogleSignInAccount? account = _googleSignIn.currentUser;
    if (account != null) return account;

    try {
      account = await _googleSignIn.signInSilently();
    } catch (_) {}
    if (account != null || !interactive) return account;

    try {
      account = await _googleSignIn.signIn();
      if (account != null) {
        AppLogService.instance.info(
          'GoogleAuth',
          'Signed in to Google account',
          details: account.email,
        );
      } else {
        AppLogService.instance.warn('GoogleAuth', 'Google Sign-In cancelled');
      }
      return account;
    } on PlatformException catch (e, st) {
      AppLogService.instance.error(
        'GoogleAuth',
        'Google Sign-In PlatformException (${e.code})',
        error: e,
        stackTrace: st,
      );
      if (e.code == 'sign_in_failed' &&
          ((e.message ?? '').contains('10:') ||
              (e.message ?? '').contains(' 10'))) {
        throw StateError(
          'Google Sign-In Error 10 (OAuth SHA-1 not registered). Open "Cloud Setup Info (SHA-1)" below, copy this APK\'s SHA-1 fingerprint into Firebase Console / Google Cloud Android OAuth for com.fruitpos.fruit_wholesale_pos, and enable the Google Drive API.',
        );
      }
      rethrow;
    } catch (e, st) {
      AppLogService.instance.error(
        'GoogleAuth',
        'Google Sign-In failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<GoogleSignInAccount?> signInSilently() async {
    return ensureGoogleAccount(interactive: false);
  }

  Future<GoogleSignInAccount?> signIn() async {
    return ensureGoogleAccount(interactive: true);
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    AppLogService.instance.info('GoogleAuth', 'Signed out of Google & Firebase');
  }

  Future<(drive.DriveApi, _GoogleAuthClient)> _createDriveClient() async {
    final account = await ensureGoogleAccount(interactive: true);
    if (account == null) {
      throw StateError('Google Sign-In was cancelled.');
    }
    final headers = await account.authHeaders;
    final client = _GoogleAuthClient(headers);
    return (drive.DriveApi(client), client);
  }

  Future<String> _ensureBackupFolderId(drive.DriveApi driveApi) async {
    final safeName = backupFolderName.replaceAll("'", r"\'");
    final existing = await driveApi.files.list(
      q: "name = '$safeName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      spaces: 'drive',
      pageSize: 5,
      $fields: 'files(id,name)',
    );
    final folders = existing.files ?? const <drive.File>[];
    if (folders.isNotEmpty && folders.first.id != null) {
      return folders.first.id!;
    }

    final folderMeta = drive.File()
      ..name = backupFolderName
      ..mimeType = 'application/vnd.google-apps.folder'
      ..description = 'Dedicated cloud backup folder for Fruit Wholesale POS';
    final created = await driveApi.files.create(
      folderMeta,
      $fields: 'id,name',
    );
    final id = created.id ?? '';
    if (id.isEmpty) {
      throw StateError('Failed to create Google Drive backup folder.');
    }
    AppLogService.instance.info(
      'GoogleDrive',
      'Created dedicated backup folder "$backupFolderName"',
      details: id,
    );
    return id;
  }

  Future<DriveBackupFile> uploadBackup() async {
    final (driveApi, client) = await _createDriveClient();
    try {
      final folderId = await _ensureBackupFolderId(driveApi);
      final backupService = BackupService(_db, _settingsService);
      final map = await backupService.buildFullBackupMap();
      final jsonBytes = Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(map)),
      );

      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'fruit_pos_backup_$stamp.json';

      final fileMeta = drive.File()
        ..name = fileName
        ..mimeType = 'application/json'
        ..parents = <String>[folderId]
        ..description = 'Fruit Wholesale POS v1.1.4_patch_01 Cloud Backup'
        ..appProperties = {
          'app': 'fruit_wholesale_pos',
          'version': '1.1.4_patch_01',
          'folder': backupFolderName,
        };

      final media = drive.Media(
        Stream<List<int>>.value(jsonBytes),
        jsonBytes.length,
        contentType: 'application/json',
      );

      final created = await driveApi.files.create(
        fileMeta,
        uploadMedia: media,
        $fields: 'id,name,modifiedTime,size',
      );

      AppLogService.instance.info(
        'GoogleDrive',
        'Backup uploaded to Google Drive folder "$backupFolderName"',
        details: '${created.name ?? fileName} (${jsonBytes.length} bytes)',
      );
      return DriveBackupFile(
        id: created.id ?? '',
        name: created.name ?? fileName,
        modifiedTime: created.modifiedTime?.toLocal() ?? DateTime.now(),
        sizeBytes: int.tryParse(created.size ?? '') ?? jsonBytes.length,
      );
    } catch (e, st) {
      AppLogService.instance.error(
        'GoogleDrive',
        'Google Drive upload failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<List<DriveBackupFile>> listBackups() async {
    final (driveApi, client) = await _createDriveClient();
    try {
      final res = await driveApi.files.list(
        q: "name contains 'fruit_pos_backup_' and trashed = false",
        orderBy: 'modifiedTime desc',
        pageSize: 25,
        $fields: 'files(id,name,modifiedTime,size)',
      );
      final files = res.files ?? const <drive.File>[];
      return files
          .where((f) => f.id != null && f.name != null)
          .map(
            (f) => DriveBackupFile(
              id: f.id!,
              name: f.name!,
              modifiedTime: f.modifiedTime?.toLocal(),
              sizeBytes: int.tryParse(f.size ?? ''),
            ),
          )
          .toList();
    } finally {
      client.close();
    }
  }

  Future<void> restoreBackup(String fileId) async {
    final (driveApi, client) = await _createDriveClient();
    try {
      final response = await driveApi.files.get(
        fileId,
        downloadOptions: drive.DownloadOptions.fullMedia,
      );
      if (response is! drive.Media) {
        throw const FormatException('Failed to download Google Drive backup.');
      }

      final bytesBuilder = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        bytesBuilder.add(chunk);
      }

      final rawJson = utf8.decode(bytesBuilder.takeBytes());
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid Fruit POS backup JSON file.');
      }

      await BackupService(_db, _settingsService).restoreFullBackupMap(decoded);
      AppLogService.instance.info(
        'GoogleDrive',
        'Restored backup from Google Drive',
        details: 'File ID: $fileId',
      );
    } catch (e, st) {
      AppLogService.instance.error(
        'GoogleDrive',
        'Google Drive restore failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    } finally {
      client.close();
    }
  }
}
