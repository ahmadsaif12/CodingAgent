import 'dart:typed_data';

import 'download_stub.dart'
    if (dart.library.io) 'download_io.dart'
    if (dart.library.js_interop) 'download_web.dart' as impl;

Future<String> saveBytes(Uint8List bytes, String filename) =>
    impl.saveBytes(bytes, filename);
