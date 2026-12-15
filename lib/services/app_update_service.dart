import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_log_service.dart';

class AppReleaseInfo {
  final String version;
  final String tagName;
  final String releaseNotes;
  final String htmlUrl;
  final String? apkDownloadUrl;
  final String? apkFileName;
  final int? apkSizeBytes;

  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.releaseNotes,
    required this.htmlUrl,
    this.apkDownloadUrl,
    this.apkFileName,
    this.apkSizeBytes,
  });
}

/// Checks GitHub Releases (`Kadiya99/Fruit-Wholesale-POS`), downloads release APKs
/// with progress reporting, and triggers Android's native Package Installer.
class AppUpdateService {
  static const String currentVersion = '1.2.0';
  static const String githubRepo = 'Kadiya99/Fruit-Wholesale-POS';
  static const _channel = MethodChannel('com.fruitpos/app_updater');

  static AppReleaseInfo? latestAvailable;

  /// Compares two version strings including `_patch_XX` suffixes
  /// (e.g. "1.1.4" < "1.1.4_patch_01" < "1.1.4_patch_02" < "1.1.5").
  /// Returns >0 if `a > b`, 0 if equal, <0 if `a < b`.
  static int compareVersions(String a, String b) {
    final pa = _parseVersionParts(a);
    final pb = _parseVersionParts(b);
    for (int i = 0; i < 4; i++) {
      if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
    }
    return 0;
  }

  static List<int> _parseVersionParts(String raw) {
    var cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
    int patchSuffix = 0;
    final patchMatch = RegExp(
      r'[_-]?patch[_-]?(\d+)$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (patchMatch != null) {
      patchSuffix = int.tryParse(patchMatch.group(1) ?? '') ?? 0;
      cleaned = cleaned.substring(0, patchMatch.start);
    }
    cleaned = cleaned.split('-').first.split('_').first;
    final parts = cleaned.split('.');
    return [
      parts.isNotEmpty ? (int.tryParse(parts[0].replaceAll(RegExp(r'\D'), '')) ?? 0) : 0,
      parts.length > 1 ? (int.tryParse(parts[1].replaceAll(RegExp(r'\D'), '')) ?? 0) : 0,
      parts.length > 2 ? (int.tryParse(parts[2].replaceAll(RegExp(r'\D'), '')) ?? 0) : 0,
      patchSuffix,
    ];
  }

  /// Queries GitHub Releases (all published releases including patch releases)
  /// and selects the highest semantic+patch version so patch_03+ releases are never missed.
  static Future<AppReleaseInfo?> checkLatestRelease({bool silent = true}) async {
    try {
      final uri = Uri.parse(
        'https://api.github.com/repos/$githubRepo/releases?per_page=15',
      );
      final res = await http.get(
        uri,
        headers: const {
          'Accept': 'application/vnd.github+json',
          'Cache-Control': 'no-cache',
          'User-Agent': 'FruitWholesalePOS/$currentVersion',
        },
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 404) return null;
      if (res.statusCode >= 400) {
        if (!silent) throw Exception('GitHub returned HTTP ${res.statusCode}');
        return null;
      }

      final decoded = jsonDecode(res.body);
      final List<Map<String, dynamic>> candidates = [];
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is Map && entry['draft'] != true) {
            candidates.add(Map<String, dynamic>.from(entry));
          }
        }
      } else if (decoded is Map<String, dynamic> && decoded['draft'] != true) {
        candidates.add(decoded);
      }
      if (candidates.isEmpty) return null;

      AppReleaseInfo? best;
      for (final map in candidates) {
        final tag = (map['tag_name'] as String?)?.trim() ?? '';
        if (tag.isEmpty) continue;
        final cleanVer = tag.replaceFirst(RegExp(r'^[vV]'), '');
        final notes = (map['body'] as String?)?.trim() ?? '';
        final htmlUrl = (map['html_url'] as String?)?.trim() ??
            'https://github.com/$githubRepo/releases';

        String? apkUrl;
        String? apkName;
        int? apkSize;
        final assets = map['assets'];
        if (assets is List) {
          for (final a in assets) {
            if (a is Map) {
              final name = (a['name'] as String?) ?? '';
              if (name.toLowerCase().endsWith('.apk')) {
                apkUrl = a['browser_download_url'] as String?;
                apkName = name;
                apkSize = (a['size'] as num?)?.toInt();
                break;
              }
            }
          }
        }

        final info = AppReleaseInfo(
          version: cleanVer.isNotEmpty ? cleanVer : tag,
          tagName: tag,
          releaseNotes: notes,
          htmlUrl: htmlUrl,
          apkDownloadUrl: apkUrl,
          apkFileName: apkName,
          apkSizeBytes: apkSize,
        );
        if (best == null || compareVersions(info.version, best.version) > 0) {
          best = info;
        }
      }

      if (best != null && compareVersions(best.version, currentVersion) > 0) {
        latestAvailable = best;
      }
      return best;
    } catch (e) {
      AppLogService.instance.warn(
        'Updater',
        'Update check failed',
        details: '$e',
      );
      if (!silent) rethrow;
      return null;
    }
  }

  static bool isNewer(AppReleaseInfo? info) {
    if (info == null || info.version.isEmpty) return false;
    return compareVersions(info.version, currentVersion) > 0;
  }

  static bool isTrustedDownloadUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return false;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'github.com' ||
        host.endsWith('.github.com') ||
        host == 'githubusercontent.com' ||
        host.endsWith('.githubusercontent.com');
  }

  static String sanitizeApkFileName(String? rawName, String version) {
    final fallback =
        'FruitWholesalePOS-${version.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.apk';
    if (rawName == null || rawName.trim().isEmpty) return fallback;
    final base = p.basename(rawName.trim());
    final cleaned = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isEmpty ||
        cleaned.contains('..') ||
        !cleaned.toLowerCase().endsWith('.apk')) {
      return fallback;
    }
    return cleaned;
  }

  /// Downloads the release APK with live progress (0.0 .. 1.0) and returns its file path.
  static Future<String> downloadApk({
    required AppReleaseInfo release,
    required void Function(double progress) onProgress,
  }) async {
    final url = release.apkDownloadUrl;
    if (url == null || url.isEmpty) {
      throw StateError('No APK file attached to release ${release.tagName}.');
    }
    if (!isTrustedDownloadUrl(url)) {
      throw StateError('Refused untrusted update download URL.');
    }

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url));
      request.headers['User-Agent'] = 'FruitWholesalePOS/$currentVersion';
      final response = await client.send(request);
      if (response.statusCode >= 400) {
        throw Exception('Download failed (HTTP ${response.statusCode})');
      }

      final total = response.contentLength ?? release.apkSizeBytes ?? 0;
      final cacheDir = await getTemporaryDirectory();
      final fileName = sanitizeApkFileName(release.apkFileName, release.version);
      final outPath = p.normalize(p.join(cacheDir.path, fileName));
      if (!p.isWithin(p.normalize(cacheDir.path), outPath)) {
        throw StateError('Unsafe update destination path.');
      }
      final outFile = File(outPath);
      final sink = outFile.openWrite();

      int received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      onProgress(1.0);
      AppLogService.instance.info(
        'Updater',
        'Downloaded update APK',
        details: '$outPath ($received bytes)',
      );
      return outPath;
    } finally {
      client.close();
    }
  }

  /// Invokes Android's native Package Installer via FileProvider.
  /// Returns `'STARTED'` or `'PERMISSION_REQUIRED'`.
  static Future<String> installApk(String apkPath) async {
    final res = await _channel.invokeMethod<String>('installApk', {
      'path': apkPath,
    });
    return res ?? 'STARTED';
  }

  static Future<void> openReleasePage(String url) async {
    await _channel.invokeMethod<bool>('openUrl', {'url': url});
  }
}
