import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_updater.dart';

bool _autoChecked = false;

/// Silent one-time update check after the first frame (app startup).
/// All errors are swallowed — being offline must never break startup.
Future<void> autoCheckForUpdateOnce(BuildContext context) async {
  if (_autoChecked) return;
  _autoChecked = true;
  try {
    final update = await AppUpdater.checkForUpdate();
    if (update != null && context.mounted) {
      await showUpdateDialog(context, update);
    }
  } catch (_) {
    // Silent: no network, GitHub rate limit, etc.
  }
}

/// Manual check (Settings): tells the user the result either way.
Future<void> checkForUpdatesNow(BuildContext context) async {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  UpdateInfo? update;
  try {
    update = await AppUpdater.checkForUpdate();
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
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tap "Install" in the system dialog to finish updating.')),
        );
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
            'Version ${update.versionName}+${update.buildNumber} is ready'
            '${update.sizeLabel}.',
          ),
          const SizedBox(height: 8),
          const Text('The app will download the new APK and open the Android installer.'),
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress),
            const SizedBox(height: 8),
            Text(_progress == null
                ? 'Downloading...'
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
          onPressed: _downloading ? null : () => Navigator.of(context).pop(),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: _downloading ? null : _downloadAndInstall,
          child: Text(_downloading ? 'Downloading...' : 'Download & install'),
        ),
      ],
    );
  }
}
