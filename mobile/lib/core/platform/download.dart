import 'dart:typed_data';

import 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart' as impl;

/// Saves bytes as a file: a browser download on the web. False where that isn't possible
/// (the Android app for now), so the caller can say so.
bool saveFile(String fileName, Uint8List bytes, String mimeType) => impl.saveFile(fileName, bytes, mimeType);
