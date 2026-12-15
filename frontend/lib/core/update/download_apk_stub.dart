Future<String> downloadApkToTemp(
  String url,
  String fileName, {
  void Function(int received, int total)? onProgress,
}) async =>
    throw UnsupportedError('APK downloads are not supported on this platform');
