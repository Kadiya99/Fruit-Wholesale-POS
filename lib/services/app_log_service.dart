import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

enum AppLogLevel {
  info('INFO'),
  warning('WARN'),
  error('ERROR');

  final String label;
  const AppLogLevel(this.label);

  static AppLogLevel fromLabel(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'WARN':
      case 'WARNING':
        return AppLogLevel.warning;
      case 'ERROR':
        return AppLogLevel.error;
      default:
        return AppLogLevel.info;
    }
  }
}

class AppLogEntry {
  final DateTime timestamp;
  final AppLogLevel level;
  final String category;
  final String message;
  final String? details;

  const AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.category,
    required this.message,
    this.details,
  });

  Map<String, dynamic> toJson() => {
        'ts': timestamp.toIso8601String(),
        'level': level.label,
        'cat': category,
        'msg': message,
        if (details != null && details!.isNotEmpty) 'details': details,
      };

  factory AppLogEntry.fromJson(Map<String, dynamic> map) {
    return AppLogEntry(
      timestamp:
          DateTime.tryParse((map['ts'] as String?) ?? '') ?? DateTime.now(),
      level: AppLogLevel.fromLabel(map['level'] as String?),
      category: (map['cat'] as String?) ?? 'General',
      message: (map['msg'] as String?) ?? '',
      details: map['details'] as String?,
    );
  }

  String formatLine() {
    final ts = DateFormat('yyyy-MM-dd HH:mm:ss').format(timestamp.toLocal());
    final base = '[$ts] [${level.label}] [$category] $message';
    if (details != null && details!.trim().isNotEmpty) {
      return '$base\n  $details';
    }
    return base;
  }
}

/// Persistent rolling in-app diagnostic logger for troubleshooting Cloud Sync,
/// Google Drive, Licensing, Thermal Printing, Backups, and runtime errors.
class AppLogService extends ChangeNotifier {
  AppLogService._();

  static final AppLogService instance = AppLogService._();
  static const int maxEntries = 500;

  final List<AppLogEntry> _entries = [];
  bool _loaded = false;
  File? _logFile;

  List<AppLogEntry> get entries => List.unmodifiable(_entries);

  Future<void> initialize() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docsDir.path, 'logs'));
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      _logFile = File(p.join(dir.path, 'pos_app_logs.jsonl'));
      if (_logFile!.existsSync()) {
        final lines = await _logFile!.readAsLines(encoding: utf8);
        final parsed = <AppLogEntry>[];
        for (final line in lines) {
          if (line.trim().isEmpty) continue;
          try {
            final map = jsonDecode(line);
            if (map is Map<String, dynamic>) {
              parsed.add(AppLogEntry.fromJson(map));
            }
          } catch (_) {}
        }
        _entries
          ..clear()
          ..addAll(parsed.reversed.take(maxEntries));
        notifyListeners();
      }
    } catch (_) {
      // Non-fatal in unit tests or environments without path_provider
    }
  }

  void info(String category, String message, {String? details}) {
    _add(AppLogLevel.info, category, message, details: details);
  }

  void warn(String category, String message, {String? details}) {
    _add(AppLogLevel.warning, category, message, details: details);
  }

  void error(
    String category,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? details,
  }) {
    final parts = <String>[
      if (details != null && details.trim().isNotEmpty) details.trim(),
      if (error != null) '$error',
      if (stackTrace != null)
        stackTrace.toString().split('\n').take(6).join('\n'),
    ];
    _add(
      AppLogLevel.error,
      category,
      message,
      details: parts.isNotEmpty ? parts.join('\n') : null,
    );
  }

  void _add(
    AppLogLevel level,
    String category,
    String message, {
    String? details,
  }) {
    final entry = AppLogEntry(
      timestamp: DateTime.now(),
      level: level,
      category: category,
      message: message,
      details: details,
    );
    _entries.insert(0, entry);
    if (_entries.length > maxEntries) {
      _entries.removeRange(maxEntries, _entries.length);
    }
    notifyListeners();
    _persistEntry(entry);
  }

  Future<void> _persistEntry(AppLogEntry entry) async {
    final file = _logFile;
    if (file == null) return;
    try {
      await file.writeAsString(
        '${jsonEncode(entry.toJson())}\n',
        mode: FileMode.append,
        encoding: utf8,
      );
    } catch (_) {}
  }

  Future<void> clearLogs() async {
    _entries.clear();
    notifyListeners();
    final file = _logFile;
    if (file != null) {
      try {
        if (file.existsSync()) {
          await file.writeAsString('', encoding: utf8);
        }
      } catch (_) {}
    }
  }

  String exportAsText({AppLogLevel? levelFilter, String query = ''}) {
    final filtered = filterEntries(levelFilter: levelFilter, query: query);
    if (filtered.isEmpty) return 'No logs recorded.';
    return filtered.map((e) => e.formatLine()).join('\n\n');
  }

  List<AppLogEntry> filterEntries({
    AppLogLevel? levelFilter,
    String query = '',
  }) {
    final q = query.trim().toLowerCase();
    return _entries.where((e) {
      if (levelFilter != null && e.level != levelFilter) return false;
      if (q.isEmpty) return true;
      return e.category.toLowerCase().contains(q) ||
          e.message.toLowerCase().contains(q) ||
          (e.details?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  Future<String> shareLogFile() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docsDir.path, 'logs'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final exportPath = p.join(dir.path, 'fruit_pos_logs_$stamp.txt');
    final file = File(exportPath);
    await file.writeAsString(exportAsText(), encoding: utf8);
    await Share.shareXFiles(
      [XFile(exportPath)],
      subject: 'Fruit Wholesale POS Logs ($stamp)',
    );
    return exportPath;
  }
}
