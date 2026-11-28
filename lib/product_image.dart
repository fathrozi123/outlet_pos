import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'cloud_storage.dart';

/// Gambar produk.
///  * Android/tablet: dipilih dari galeri/kamera, disalin ke folder aplikasi
///    (path file disimpan di products.image_path). Saat online, sinkronisasi
///    mengunggahnya ke cloud dan mengganti nilainya menjadi `cloud:...`.
///  * Web: langsung diunggah ke cloud storage (butuh login Sinkron Cloud).
class ProductImage {
  static final _picker = ImagePicker();

  /// Pilih gambar. Mengembalikan path baru (file lokal atau `cloud:...`),
  /// atau null kalau dibatalkan/gagal.
  static Future<String?> pick(ImageSource src) async {
    final x = await _picker.pickImage(
        source: src, maxWidth: 900, maxHeight: 900, imageQuality: 85);
    if (x == null) return null;
    if (kIsWeb) {
      try {
        final ext = p.extension(x.name);
        return await CloudStorage.upload(
            await x.readAsBytes(), 'products', ext);
      } on StateError catch (e) {
        showAppMessage(e.message);
      } catch (e) {
        showAppMessage('Gagal mengunggah gambar: $e');
      }
      return null;
    }
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'product_images'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = p.extension(x.path).isEmpty ? '.jpg' : p.extension(x.path);
    final dest =
        p.join(dir.path, 'img_${DateTime.now().millisecondsSinceEpoch}$ext');
    await File(x.path).copy(dest);
    return dest;
  }

  /// Hapus gambar dari penyimpanan (aman dipanggil dengan null).
  static Future<void> remove(String? path) async {
    if (path == null || path.isEmpty) return;
    if (CloudStorage.isCloud(path)) {
      await CloudStorage.delete(path);
      return;
    }
    if (kIsWeb) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Widget gambar penuh (BoxFit.cover), atau null kalau tidak ada/hilang.
  static Widget? image(String? path, {BoxFit fit = BoxFit.cover}) {
    if (path == null || path.isEmpty) return null;
    if (CloudStorage.isCloud(path)) return CloudImage(path, fit: fit);
    if (kIsWeb || !File(path).existsSync()) return null;
    return Image.file(File(path),
        fit: fit, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image));
  }

  /// Thumbnail kotak kecil bersudut tumpul, atau null kalau tidak ada gambar.
  static Widget? thumb(String? path, {double size = 48}) {
    final img = image(path);
    if (img == null) return null;
    return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(width: size, height: size, child: img));
  }
}
