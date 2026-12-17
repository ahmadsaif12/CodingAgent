import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/app_config.dart';
import 'download_apk.dart';

class UpdateInfo {
  final int buildNumber;
  final String versionName;
  final String apkUrl;
  final String releaseUrl;
  final int? sizeBytes;
  final String releaseName;

  const UpdateInfo({
    required this.buildNumber,
    required this.versionName,
    required this.apkUrl,
    required this.releaseUrl,
    required this.releaseName,
    this.sizeBytes,
  });

  String get sizeLabel {
    final size = sizeBytes;
    if (size == null || size <= 0) return '';
    return ' (${(size / (1024 * 1024)).toStringAsFixed(1)} MB)';
  }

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
      releaseUrl: json['html_url']?.toString() ?? '',
      releaseName: json['name']?.toString() ?? json['tag_name']?.toString() ?? '',
      sizeBytes: sizeBytes,
    );
  }
}

class AppUpdater {
  static const MethodChannel _installerChannel =
      MethodChannel('com.example.frontend/installer');
  static const _storage = FlutterSecureStorage();
  static const _lastCheckKey = 'update_last_check_at';
  static const _snoozedBuildKey = 'update_snoozed_build';
  static const _snoozedAtKey = 'update_snoozed_at';
  static const _minCheckIntervalMs = 30 * 60 * 1000;
  static const _snoozeDurationMs = 24 * 60 * 60 * 1000;
  static bool _checking = false;

  static bool get isChecking => _checking;

  static bool shouldShowUpdate({
    required int latestBuild,
    required int currentBuild,
    int? snoozedBuild,
    int? snoozedAtMs,
    required int nowMs,
  }) {
    if (latestBuild <= currentBuild) return false;
    if (snoozedBuild == latestBuild &&
        snoozedAtMs != null &&
        nowMs - snoozedAtMs < _snoozeDurationMs) {
      return false;
    }
    return true;
  }

  static Future<int?> _readInt(String key) async {
    try {
      return int.tryParse(await _storage.read(key: key) ?? '');
    } on Exception {
      return null;
    }
  }

  static Future<void> _writeInt(String key, int value) async {
    try {
      await _storage.write(key: key, value: value.toString());
    } on Exception {
      return;
    }
  }

  static Future<void> snoozeUpdate(int buildNumber) async {
    await _writeInt(_snoozedBuildKey, buildNumber);
    await _writeInt(_snoozedAtKey, DateTime.now().millisecondsSinceEpoch);
  }

  static Future<void> clearSnooze() async {
    try {
      await _storage.delete(key: _snoozedBuildKey);
      await _storage.delete(key: _snoozedAtKey);
    } on Exception {
      return;
    }
  }

  static Future<UpdateInfo?> checkForUpdate({bool force = false}) async {
    if (kIsWeb) return null;
    if (Platform.isIOS) return null; // iOS updates via App Store/TestFlight, not APK
    if (_checking) return null;
    _checking = true;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      int? snoozedBuild;
      int? snoozedAt;
      if (!force) {
        final last = await _readInt(_lastCheckKey);
        if (last != null && now - last < _minCheckIntervalMs) return null;
        snoozedBuild = await _readInt(_snoozedBuildKey);
        snoozedAt = await _readInt(_snoozedAtKey);
      }
      await _writeInt(_lastCheckKey, now);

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
      if (latest == null) return null;
      final currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;
      if (!shouldShowUpdate(
        latestBuild: latest.buildNumber,
        currentBuild: currentBuild,
        snoozedBuild: snoozedBuild,
        snoozedAtMs: snoozedAt,
        nowMs: now,
      )) {
        return null;
      }
      return latest;
    } finally {
      _checking = false;
    }
  }

  static Future<String> downloadUpdate(
    UpdateInfo update, {
    void Function(int received, int total)? onProgress,
  }) =>
      downloadApkToTemp(
        update.apkUrl,
        'coding-agent-update.apk',
        onProgress: onProgress,
      );

  static Future<String> installDownloadedApk(String path) async {
    if (kIsWeb) return 'error:Not supported on web';
    if (Platform.isIOS) return 'error:APK install not supported on iOS';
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
