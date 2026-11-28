import 'dart:typed_data';

/// Selain web: tidak dipakai (Android memakai menu berbagi).
Future<void> saveBytes(String name, Uint8List bytes, String mime) async {
  throw UnsupportedError('Unduh berkas langsung hanya untuk versi web');
}
