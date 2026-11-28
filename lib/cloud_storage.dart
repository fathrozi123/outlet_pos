import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_service.dart';

/// Kunci untuk menampilkan pesan (SnackBar) dari kode non-widget.
final GlobalKey<ScaffoldMessengerState> appMessenger =
    GlobalKey<ScaffoldMessengerState>();

void showAppMessage(String text) {
  appMessenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Penyimpanan gambar di Supabase Storage (bucket privat "photos").
/// Nilai di kolom image_path berbentuk `cloud:products/img_123.jpg`.
class CloudStorage {
  static const bucket = 'photos';
  static const prefix = 'cloud:';
  static final Map<String, Uint8List> _mem = {};
  static final Map<String, Future<Uint8List?>> _pending = {};
  static final Map<String, DateTime> _failedAt = {};

  static bool isCloud(String? v) => v != null && v.startsWith(prefix);
  static String _key(String cloudPath) => cloudPath.substring(prefix.length);

  /// Unggah gambar, kembalikan nilai `cloud:...` untuk disimpan di database.
  static Future<String> upload(
      Uint8List bytes, String folder, String ext) async {
    if (!Cloud.signedIn) {
      throw StateError(
          'Belum masuk akun cloud. Buka menu Sinkron Cloud dan masuk dulu.');
    }
    var e = ext.toLowerCase();
    if (e.startsWith('.')) e = e.substring(1);
    if (!['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(e)) e = 'jpg';
    final mime = (e == 'jpg' || e == 'jpeg') ? 'image/jpeg' : 'image/$e';
    final key = '$folder/img_${DateTime.now().millisecondsSinceEpoch}.$e';
    await Cloud.client.storage
        .from(bucket)
        .uploadBinary(key, bytes, fileOptions: FileOptions(contentType: mime));
    final cp = '$prefix$key';
    _mem[cp] = bytes;
    await _writeCache(cp, bytes);
    return cp;
  }

  /// Ambil byte gambar (dari memori, cache perangkat, lalu cloud).
  static Future<Uint8List?> fetch(String cloudPath) async {
    final hit = _mem[cloudPath];
    if (hit != null) return hit;
    final inflight = _pending[cloudPath];
    if (inflight != null) return inflight;
    final f = _load(cloudPath);
    _pending[cloudPath] = f;
    try {
      return await f;
    } finally {
      _pending.remove(cloudPath);
    }
  }

  static Future<Uint8List?> _load(String cp) async {
    final cached = await _readCache(cp);
    if (cached != null) {
      _mem[cp] = cached;
      return cached;
    }
    if (!Cloud.signedIn) return null;
    final fail = _failedAt[cp];
    if (fail != null && DateTime.now().difference(fail).inSeconds < 30) {
      return null; // baru gagal: jangan dicoba terus-menerus
    }
    try {
      final b = await Cloud.client.storage.from(bucket).download(_key(cp));
      _mem[cp] = b;
      _failedAt.remove(cp);
      await _writeCache(cp, b);
      return b;
    } catch (e) {
      _failedAt[cp] = DateTime.now();
      debugPrint('gambar $cp: $e');
      return null;
    }
  }

  static Future<void> delete(String cloudPath) async {
    _mem.remove(cloudPath);
    try {
      final f = await _file(cloudPath);
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
    try {
      if (Cloud.signedIn) {
        await Cloud.client.storage.from(bucket).remove([_key(cloudPath)]);
      }
    } catch (e) {
      debugPrint('hapus gambar $cloudPath: $e');
    }
  }

  // cache di perangkat (Android/iOS) supaya gambar tampil saat offline
  static Future<File?> _file(String cp) async {
    if (kIsWeb) return null;
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'cloud_cache'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return File(p.join(dir.path, _key(cp).replaceAll('/', '_')));
  }

  static Future<Uint8List?> _readCache(String cp) async {
    try {
      final f = await _file(cp);
      if (f != null && await f.exists()) return await f.readAsBytes();
    } catch (_) {}
    return null;
  }

  static Future<void> _writeCache(String cp, Uint8List b) async {
    try {
      final f = await _file(cp);
      if (f != null) await f.writeAsBytes(b, flush: true);
    } catch (_) {}
  }
}

/// Menampilkan gambar dari cloud storage (atau cache perangkat).
class CloudImage extends StatefulWidget {
  final String path;
  final BoxFit fit;
  const CloudImage(this.path, {super.key, this.fit = BoxFit.cover});
  @override
  State<CloudImage> createState() => _CloudImageState();
}

class _CloudImageState extends State<CloudImage> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CloudImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _bytes = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final b = await CloudStorage.fetch(widget.path);
    if (!mounted) return;
    setState(() {
      _bytes = b;
      _failed = b == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = _bytes;
    if (b != null) {
      return Image.memory(b,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image));
    }
    if (_failed) {
      return const Center(
          child: Icon(Icons.image_not_supported_outlined, color: Colors.grey));
    }
    return const Center(
        child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)));
  }
}
