import 'dart:typed_data';

Future<String> saveBytes(Uint8List bytes, String filename) async =>
    'Download the file to save it (unsupported on this platform): $filename';
