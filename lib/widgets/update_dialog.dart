import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/app_update_service.dart';

/// Shows an update check / download / install dialog for Fruit Wholesale POS (Android).
class AppUpdateDialog extends StatefulWidget {
  final AppReleaseInfo? preloadedRelease;

  const AppUpdateDialog({super.key, this.preloadedRelease});

  static Future<void> checkAndShow(
    BuildContext context, {
    AppReleaseInfo? preloadedRelease,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AppUpdateDialog(preloadedRelease: preloadedRelease),
    );
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  AppReleaseInfo? _release;
  bool _checking = true;
  bool _downloading = false;
  double _progress = 0.0;
  String? _downloadedApkPath;
  String? _error;
  String? _statusNote;

  @override
  void initState() {
    super.initState();
    if (widget.preloadedRelease != null) {
      _release = widget.preloadedRelease;
      _checking = false;
    } else {
      _runCheck();
    }
  }

  Future<void> _runCheck() async {
    setState(() {
      _checking = true;
      _error = null;
      _statusNote = null;
    });
    try {
      final info = await AppUpdateService.checkLatestRelease(silent: false);
      if (!mounted) return;
      setState(() {
        _release = info;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _error = '$e';
      });
    }
  }

  Future<void> _downloadAndInstall() async {
    final rel = _release;
    if (rel == null) return;
    if (rel.apkDownloadUrl == null || rel.apkDownloadUrl!.isEmpty) {
      await AppUpdateService.openReleasePage(rel.htmlUrl);
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0.0;
      _error = null;
      _statusNote = null;
    });

    try {
      final apkPath = _downloadedApkPath ??
          await AppUpdateService.downloadApk(
            release: rel,
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          );
      _downloadedApkPath = apkPath;
      final res = await AppUpdateService.installApk(apkPath);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        if (res == 'PERMISSION_REQUIRED') {
          _statusNote =
              'Please allow "Install unknown apps" for Fruit Wholesale POS, then tap Install again.';
        } else {
          _statusNote = 'Installer opened. Follow Android prompt to update.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    final hasNewer = AppUpdateService.isNewer(_release);

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            hasNewer ? Icons.system_update_alt : Icons.verified_outlined,
            color: hasNewer ? Colors.green.shade700 : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hasNewer
                  ? '${s.updateAvailable} (v${_release!.version})'
                  : s.checkForUpdates,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Current version: v${AppUpdateService.currentVersion}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_checking)
              Row(
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s.checkingUpdates)),
                ],
              )
            else if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Colors.red.shade700),
              )
            else if (!hasNewer)
              Text(
                '${s.upToDateMsg} (v${AppUpdateService.currentVersion}).',
                style: TextStyle(
                  color: Colors.green.shade800,
                  fontWeight: FontWeight.w600,
                ),
              )
            else ...[
              if (_release!.releaseNotes.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: SingleChildScrollView(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _release!.releaseNotes,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                ),
              if (_downloading) ...[
                const SizedBox(height: 14),
                Text(
                  '${s.downloadingUpdate} ${(_progress * 100).round()}%',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                ),
              ],
              if (_statusNote != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusNote!,
                  style: TextStyle(
                    color: Colors.green.shade800,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _downloading
              ? null
              : () {
                  final url = _release?.htmlUrl.isNotEmpty == true
                      ? _release!.htmlUrl
                      : 'https://github.com/${AppUpdateService.githubRepo}/releases';
                  AppUpdateService.openReleasePage(url);
                },
          icon: const Icon(Icons.open_in_new, size: 16),
          label: Text(s.openGitHubReleases),
        ),
        TextButton(
          onPressed: _downloading ? null : () => Navigator.pop(context),
          child: Text(s.close),
        ),
        if (!_checking && hasNewer)
          FilledButton.icon(
            onPressed: _downloading ? null : _downloadAndInstall,
            icon: const Icon(Icons.download_outlined),
            label: Text(
              _downloadedApkPath != null
                  ? s.t('ස්ථාපනය කරන්න', 'Install Now')
                  : s.downloadAndInstall,
            ),
          ),
      ],
    );
  }
}
