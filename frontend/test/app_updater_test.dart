import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/update/app_updater.dart';

Map<String, dynamic> releaseJson({
  String body = '',
  List<Map<String, dynamic>> assets = const [],
}) {
  return {
    'tag_name': 'latest-build',
    'name': 'Latest build 1001',
    'body': body,
    'assets': assets,
  };
}

Map<String, dynamic> apkAsset(String name, int size) => {
      'name': name,
      'browser_download_url': 'https://example.com/$name',
      'size': size,
    };

void main() {
  test('parseRelease reads BUILD_NUMBER and VERSION_NAME from body', () {
    final info = UpdateInfo.parseRelease(releaseJson(
      body: 'Auto-built by CI.\n\nVERSION_NAME=1.2.3\nBUILD_NUMBER=1042\n',
      assets: [apkAsset('coding-agent-1.2.3+1042.apk', 58000000)],
    ));
    expect(info, isNotNull);
    expect(info!.buildNumber, 1042);
    expect(info.versionName, '1.2.3');
    expect(info.apkUrl, 'https://example.com/coding-agent-1.2.3+1042.apk');
    expect(info.sizeBytes, 58000000);
    expect(info.sizeLabel, contains('MB'));
  });

  test('parseRelease falls back to +build in the asset file name', () {
    final info = UpdateInfo.parseRelease(releaseJson(
      assets: [apkAsset('coding-agent-1.0.0+1007.apk', 1234)],
    ));
    expect(info, isNotNull);
    expect(info!.buildNumber, 1007);
    expect(info.versionName, '1.0.0');
  });

  test('parseRelease returns null without an APK asset', () {
    final info = UpdateInfo.parseRelease(releaseJson(
      body: 'BUILD_NUMBER=1001\n',
      assets: [
        {'name': 'notes.txt', 'browser_download_url': 'https://example.com/x'}
      ],
    ));
    expect(info, isNull);
  });

  test('parseRelease returns null when no build number is found', () {
    final info = UpdateInfo.parseRelease(releaseJson(
      assets: [apkAsset('coding-agent.apk', 1234)],
    ));
    expect(info, isNull);
  });
}
