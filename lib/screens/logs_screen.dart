import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/app_log_service.dart';

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  AppLogLevel? _levelFilter;
  String _searchQuery = '';
  static final _tsFmt = DateFormat('yyyy-MM-dd HH:mm:ss');

  Color _levelColor(AppLogLevel level) {
    switch (level) {
      case AppLogLevel.error:
        return Colors.red.shade700;
      case AppLogLevel.warning:
        return Colors.orange.shade800;
      case AppLogLevel.info:
        return Colors.teal.shade700;
    }
  }

  IconData _levelIcon(AppLogLevel level) {
    switch (level) {
      case AppLogLevel.error:
        return Icons.error_outline;
      case AppLogLevel.warning:
        return Icons.warning_amber_outlined;
      case AppLogLevel.info:
        return Icons.info_outline;
    }
  }

  Future<void> _copyLogs() async {
    final s = context.read<AppState>().strings;
    final text = AppLogService.instance.exportAsText(
      levelFilter: _levelFilter,
      query: _searchQuery,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s.logsCopied),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  Future<void> _shareLogs() async {
    try {
      await AppLogService.instance.shareLogFile();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Future<void> _clearLogs() async {
    final s = context.read<AppState>().strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.clearLogs),
        content: Text(s.clearLogsConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await AppLogService.instance.clearLogs();
    }
  }

  void _showEntryDetail(AppLogEntry entry) {
    final s = context.read<AppState>().strings;
    final fullText = entry.formatLine();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(_levelIcon(entry.level), color: _levelColor(entry.level)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '[${entry.level.label}] ${entry.category}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            fullText,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: fullText));
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(s.logsCopied)),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 18),
            label: Text(s.copyLogs),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;

    return AnimatedBuilder(
      animation: AppLogService.instance,
      builder: (context, _) {
        final logs = AppLogService.instance.filterEntries(
          levelFilter: _levelFilter,
          query: _searchQuery,
        );
        final allCount = AppLogService.instance.entries.length;
        final errCount = AppLogService.instance.entries
            .where((e) => e.level == AppLogLevel.error)
            .length;
        final warnCount = AppLogService.instance.entries
            .where((e) => e.level == AppLogLevel.warning)
            .length;

        return Scaffold(
          appBar: AppBar(
            title: Text(s.appLogsTitle),
            actions: [
              IconButton(
                tooltip: s.copyLogs,
                icon: const Icon(Icons.copy_all_outlined),
                onPressed: logs.isEmpty ? null : _copyLogs,
              ),
              IconButton(
                tooltip: s.shareLogs,
                icon: const Icon(Icons.share_outlined),
                onPressed: logs.isEmpty ? null : _shareLogs,
              ),
              IconButton(
                tooltip: s.clearLogs,
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: allCount == 0 ? null : _clearLogs,
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.searchLogsHint,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text('${s.logFilterAll} ($allCount)'),
                      selected: _levelFilter == null,
                      onSelected: (_) => setState(() => _levelFilter = null),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('${s.logFilterErrors} ($errCount)'),
                      selected: _levelFilter == AppLogLevel.error,
                      onSelected: (_) =>
                          setState(() => _levelFilter = AppLogLevel.error),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('${s.logFilterWarnings} ($warnCount)'),
                      selected: _levelFilter == AppLogLevel.warning,
                      onSelected: (_) =>
                          setState(() => _levelFilter = AppLogLevel.warning),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(s.logFilterInfo),
                      selected: _levelFilter == AppLogLevel.info,
                      onSelected: (_) =>
                          setState(() => _levelFilter = AppLogLevel.info),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: logs.isEmpty
                    ? Center(child: Text(s.noLogsYet))
                    : ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: logs.length,
                        itemBuilder: (ctx, i) {
                          final entry = logs[i];
                          final color = _levelColor(entry.level);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.14),
                                child: Icon(
                                  _levelIcon(entry.level),
                                  color: color,
                                  size: 20,
                                ),
                              ),
                              title: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      entry.category,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: color,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _tsFmt.format(entry.timestamp.toLocal()),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.message,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (entry.details != null &&
                                        entry.details!.trim().isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        entry.details!,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              onTap: () => _showEntryDetail(entry),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
