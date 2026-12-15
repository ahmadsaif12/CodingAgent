import 'download_apk_stub.dart'
    if (dart.library.io) 'download_apk_io.dart' as impl;

/// Downloads [url] to a temp file named [fileName]; returns its path.
/// Only the IO implementation really downloads (Android/desktop).
Future<String> downloadApkToTemp(
  String url,
  String fileName, {
  void Function(int received, int total)? onProgress,
}) =>
    impl.downloadApkToTemp(url, fileName, onProgress: onProgress);
