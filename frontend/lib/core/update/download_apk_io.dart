import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

Future<String> downloadApkToTemp(
  String url,
  String fileName, {
  void Function(int received, int total)? onProgress,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  if (await file.exists()) await file.delete();
  final dio = Dio(BaseOptions(headers: {'User-Agent': 'CodingAgent-App'}));
  await dio.download(
    url,
    file.path,
    onReceiveProgress: (received, total) {
      if (total > 0) onProgress?.call(received, total);
    },
  );
  return file.path;
}
