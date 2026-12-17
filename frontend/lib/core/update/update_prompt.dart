import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/app_config.dart';
import 'app_updater.dart';

Future<void> maybePromptForUpdate(BuildContext context) async {
  try {
    final update = await AppUpdater.checkForUpdate();
    if (update != null && context.mounted) {
      await showUpdateDialog(context, update);
    }
  } on Exception {
    return;
  }
}

Future<void> checkForUpdatesNow(BuildContext context) async {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  UpdateInfo? update;
  try {
    update = await AppUpdater.checkForUpdate(force: true);
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not check for updates. Check your connection.')),
    );
    return;
  }
  if (!context.mounted) return;
  if (update == null) {
    final info = await PackageInfo.fromPlatform();
    messenger.showSnackBar(
      SnackBar(content: Text('You are up to date (${info.version}+${info.buildNumber}).')),
    );
    return;
  }
  await showUpdateDialog(context, update);
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo update) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _UpdateDialog(update: update),
  );
}

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo update;
  const _UpdateDialog({required this.update});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double? _progress;
  String? _error;

  Future<void> _downloadAndInstall() async {
    setState(() {
      _downloading = true;
      _progress = null;
      _error = null;
    });
    try {
      final path = await AppUpdater.downloadUpdate(
        widget.update,
        onProgress: (received, total) {
          if (mounted) setState(() => _progress = received / total);
        },
      );
      if (!mounted) return;
      final result = await AppUpdater.installDownloadedApk(path);
      if (!mounted) return;
      if (result == 'installer_opened') {
        await AppUpdater.clearSnooze();
        if (!mounted) return;
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tap "Install" in the system dialog to finish updating.')),
        );
      } else if (result == 'signature_mismatch') {
        setState(() {
          _downloading = false;
          final url = widget.update.releaseUrl.isNotEmpty
              ? widget.update.releaseUrl
              : 'https://github.com/${AppConfig.githubRepo}/releases/tag/${AppConfig.updateTag}';
          _error =
              'This update is signed with a different key, so Android cannot install it over '
              'the current app. One-time fix: uninstall this app, then install build '
              '${widget.update.buildNumber} fresh from $url. After that, updates will '
              'install automatically.';
        });
      } else if (result == 'permission_required') {
        setState(() {
          _downloading = false;
          _error =
              'Android blocked the install: allow "Install unknown apps" for '
              'this app in system settings, then tap Download & install again.';
        });
      } else {
        setState(() {
          _downloading = false;
          _error = 'Install failed: ${result.replaceFirst('error:', '')}';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = 'Download failed. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    return AlertDialog(
      title: const Text('Update available'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'A new version (${update.versionName}+${update.buildNumber}) is available'
            '${update.sizeLabel}.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Download the update to get the latest fixes. Your account and local data will be kept.',
          ),
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Text(_progress == null
                ? 'Downloading update...'
                : 'Downloading ${((_progress ?? 0) * 100).toStringAsFixed(0)}%'),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _downloading
              ? null
              : () async {
                  await AppUpdater.snoozeUpdate(update.buildNumber);
                  if (context.mounted) Navigator.of(context).pop();
                },
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: _downloading ? null : _downloadAndInstall,
          child: Text(_downloading ? 'Downloading...' : 'Update now'),
        ),
      ],
    );
  }
}
