import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/app_config.dart';
import 'download_apk.dart';

/// A newer APK published by CI as a GitHub Release asset.
class UpdateInfo {
  final int buildNumber;
  final String versionName;
  final String apkUrl;
  final int? sizeBytes;
  final String releaseName;

  const UpdateInfo({
    required this.buildNumber,
    required this.versionName,
    required this.apkUrl,
    required this.releaseName,
    this.sizeBytes,
  });

  String get sizeLabel {
    final size = sizeBytes;
    if (size == null || size <= 0) return '';
    return ' (${(size / (1024 * 1024)).toStringAsFixed(1)} MB)';
  }

  /// Parses a GitHub Release JSON object (GET /repos/:owner/:repo/releases/tags/:tag).
  ///
  /// Build number priority: `BUILD_NUMBER=<n>` line in the release body
  /// (written by CI), then `+<n>` in the APK asset file name
  /// (e.g. `coding-agent-1.0.0+1001.apk`).
  static UpdateInfo? parseRelease(Map<String, dynamic> json) {
    final assets = json['assets'];
    if (assets is! List) return null;

    String? apkUrl;
    String? apkName;
    int? sizeBytes;
    int? assetBuild;
    final assetBuildRe = RegExp(r'\+(\d+)\.apk$');
    for (final asset in assets) {
      if (asset is! Map) continue;
      final name = asset['name']?.toString() ?? '';
      if (!name.endsWith('.apk')) continue;
      apkUrl = asset['browser_download_url']?.toString();
      apkName = name;
      final size = asset['size'];
      if (size is int) sizeBytes = size;
      assetBuild = int.tryParse(assetBuildRe.firstMatch(name)?.group(1) ?? '');
      break;
    }
    if (apkUrl == null || apkUrl.isEmpty) return null;

    final body = json['body']?.toString() ?? '';
    final bodyBuild =
        int.tryParse(RegExp(r'BUILD_NUMBER=(\d+)').firstMatch(body)?.group(1) ?? '');
    final buildNumber = bodyBuild ?? assetBuild;
    if (buildNumber == null) return null;

    final versionName =
        RegExp(r'VERSION_NAME=([0-9][0-9A-Za-z.\-]*)').firstMatch(body)?.group(1) ??
            RegExp(r'-([0-9]+\.[0-9]+\.[0-9]+)\+').firstMatch(apkName ?? '')?.group(1) ??
            json['tag_name']?.toString() ??
            '';

    return UpdateInfo(
      buildNumber: buildNumber,
      versionName: versionName,
      apkUrl: apkUrl,
      releaseName: json['name']?.toString() ?? json['tag_name']?.toString() ?? '',
      sizeBytes: sizeBytes,
    );
  }
}

/// Checks the CI-published rolling release and downloads/installs updates.
///
/// Android-only: on web there is no sideload install, so checks are skipped.
class AppUpdater {
  static const MethodChannel _installerChannel =
      MethodChannel('com.example.frontend/installer');
  static bool _checking = false;

  static bool get isChecking => _checking;

  /// Returns update info only when the published build is newer than the
  /// installed one. Throws on network/HTTP errors (callers decide whether
  /// to surface them; the silent startup check swallows them).
  static Future<UpdateInfo?> checkForUpdate() async {
    if (kIsWeb) return null;
    if (_checking) return null;
    _checking = true;
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final dio = Dio(BaseOptions(headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'CodingAgent-App',
      }));
      final resp = await dio.get<Map<String, dynamic>>(
        'https://api.github.com/repos/${AppConfig.githubRepo}'
        '/releases/tags/${AppConfig.updateTag}',
        options: Options(receiveTimeout: const Duration(seconds: 15)),
      );
      final data = resp.data;
      if (data == null) return null;
      final latest = UpdateInfo.parseRelease(data);
      final currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;
      if (latest == null || latest.buildNumber <= currentBuild) return null;
      return latest;
    } finally {
      _checking = false;
    }
  }

  /// Downloads the APK to the cache dir. Returns the local file path.
  static Future<String> downloadUpdate(
    UpdateInfo update, {
    void Function(int received, int total)? onProgress,
  }) =>
      downloadApkToTemp(
        update.apkUrl,
        'coding-agent-update.apk',
        onProgress: onProgress,
      );

  /// Opens the Android installer for a downloaded APK.
  ///
  /// Returns `installer_opened`, `permission_required` (user must allow
  /// "install unknown apps" for this app in system settings first), or an
  /// `error:...` string.
  static Future<String> installDownloadedApk(String path) async {
    if (kIsWeb) return 'error:Not supported on web';
    try {
      final result = await _installerChannel.invokeMethod<String>(
        'installApk',
        {'path': path},
      );
      return result ?? 'error:No response from installer';
    } on PlatformException catch (e) {
      return 'error:${e.message ?? e.code}';
    }
  }
}
