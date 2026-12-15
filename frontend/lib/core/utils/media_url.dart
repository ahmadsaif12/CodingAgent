import '../config/app_config.dart';

String resolveMediaUrl(String? url) {
  if (url == null || url.isEmpty) return '';
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final base = AppConfig.apiBaseUrl;
  return base.isEmpty ? url : '$base$url';
}
