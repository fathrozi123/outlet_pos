import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import 'db.dart';
import 'sync_service.dart';

/// Kunci akun cloud dari username kasir. Username biasa (huruf kecil, angka,
/// titik, strip, garis bawah) dipakai apa adanya; selain itu diubah ke bentuk
/// aman yang tetap unik. Pengguna tidak pernah melihat email internalnya.
String cloudKey(String username) {
  final u = username.trim().toLowerCase();
  // Username berbentuk email dipakai apa adanya sebagai email login cloud.
  if (u.length <= 100 &&
      RegExp(r'^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(u)) {
    return u;
  }
  if (u.length <= 60 && RegExp(r'^[a-z0-9_-]+(\.[a-z0-9_-]+)*$').hasMatch(u)) {
    return u;
  }
  final bytes = utf8.encode(u);
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  if (hex.length <= 60) {
    return 'x$hex';
  }
  return 'h${sha256.convert(bytes).toString().substring(0, 40)}';
}

String cloudEmail(String username) {
  final k = cloudKey(username);
  return k.contains('@') ? k : '$k@outlet.local';
}

/// Akun kasir <-> akun Supabase (login username + password, tanpa email).
class CloudAccounts {
  // Password bawaan aplikasi tidak boleh dibuatkan akun cloud.
  static const _defaultPw = {'admin123', 'karyawan123'};
  static const _pushedKey = 'cloud_acc_pushed';

  static bool _isNet(Object e) {
    final s = e.toString();
    return s.contains('SocketException') ||
        s.contains('ClientException') ||
        s.contains('Failed host lookup') ||
        s.contains('Network is unreachable') ||
        s.contains('TimeoutException') ||
        s.contains('AuthRetryableFetchException');
  }

  static String _fp(String pw, String role, String outlet, String name) =>
      sha256
          .convert(utf8.encode('$pw\u0001$role\u0001$outlet\u0001$name'))
          .toString();

  static Future<Map<String, String>> _loadPushed() async {
    try {
      final s = await Db.getSetting(_pushedKey);
      if (s == null || s.isEmpty) {
        return {};
      }
      final m = jsonDecode(s);
      if (m is Map) {
        return m.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {}
    return {};
  }

  static String _detail(Object? d) {
    if (d is Map && d['error'] != null) {
      return '${d['error']}';
    }
    return '$d';
  }

  /// Khusus Develop: kirim akun kasir yang baru/berubah ke cloud, dan hapus
  /// akun cloud yang sudah dihapus di sini. Dipanggil dari SyncService.sync().
  static Future<void> push(List<String> errs) async {
    if (!Cloud.signedIn || Session.user == null || !Session.isDevelop) {
      return;
    }
    try {
      final rows = await Db.q(
          'SELECT username, name, pw_plain, role, outlet FROM users');
      final old = await _loadPushed();
      final self = cloudKey((Session.user!['username'] ?? '') as String);

      final payload = <String, Map<String, Object?>>{};
      final fps = <String, String>{};
      final present = <String>{}; // semua akun lokal (termasuk yang dilewati)
      for (final r in rows) {
        final un = ((r['username'] ?? '') as String).trim();
        if (un.isEmpty) {
          continue;
        }
        final key = cloudKey(un);
        if (!present.add(key)) {
          errs.add(
              'Akun "$un" bentrok dengan username lain (huruf besar/kecil sama).');
          continue;
        }
        final pw = (r['pw_plain'] ?? '') as String;
        if (pw.isEmpty)
          continue; // belum pernah login: password belum diketahui
        if (_defaultPw.contains(pw)) {
          if (key != self) {
            errs.add(
                'Akun "$un" masih memakai password bawaan. Ganti dulu agar bisa sinkron.');
          }
          continue;
        }
        final role = (r['role'] ?? '') as String;
        final outlet = (r['outlet'] ?? '') as String;
        final name = (r['name'] ?? un) as String;
        final fp = _fp(pw, role, outlet, name);
        if (old[key] == fp) continue; // tidak berubah
        fps[key] = fp;
        payload[key] = {
          'key': key,
          'password': pw,
          'role': role,
          'outlet': outlet,
          'name': name,
        };
      }
      final del =
          old.keys.where((k) => !present.contains(k) && k != self).toList();
      if (payload.isEmpty && del.isEmpty) {
        return;
      }

      FunctionResponse res;
      try {
        res = await Cloud.client.functions.invoke('kelola-pegawai', body: {
          'action': 'sync_accounts',
          'accounts': payload.values.toList(),
          'delete': del,
        });
      } on FunctionException catch (e) {
        errs.add('Akun cloud: ${_detail(e.details)}');
        return;
      }

      final data = res.data;
      final pushed = Map<String, String>.from(old);
      if (data is Map) {
        for (final x in (data['results'] as List? ?? const [])) {
          if (x is! Map) {
            continue;
          }
          final k = '${x['key']}';
          if (x['ok'] == true) {
            final f = fps[k];
            if (f != null) {
              pushed[k] = f;
            }
          } else {
            errs.add('Akun $k: ${x['error'] ?? 'gagal'}');
          }
        }
        for (final x in (data['deleted'] as List? ?? const [])) {
          if (x is! Map) {
            continue;
          }
          final k = '${x['key']}';
          if (x['ok'] == true) {
            pushed.remove(k);
          } else {
            errs.add('Hapus akun $k: ${x['error'] ?? 'gagal'}');
          }
        }
      }
      await Db.setSetting(_pushedKey, jsonEncode(pushed));
    } catch (e) {
      if (_isNet(e)) return; // offline: dicoba lagi pada sinkron berikutnya
      errs.add('Akun cloud: $e');
    }
  }

  /// Dipakai saat login lokal gagal: akun mungkin dibuat atau diganti
  /// passwordnya dari perangkat lain. Coba masuk lewat cloud, lalu salin
  /// akunnya ke perangkat ini. Hanya untuk Develop dan karyawan.
  static Future<Rec?> loginViaCloud(String username, String password) async {
    if (!Cloud.ready || username.isEmpty || password.isEmpty) {
      return null;
    }
    try {
      final ok = await Cloud.attach(username, password, verify: true)
          .timeout(const Duration(seconds: 15));
      if (!ok) {
        Cloud.forget();
        return null;
      }
      final uid = Cloud.client.auth.currentUser?.id;
      if (uid == null) {
        Cloud.forget();
        return null;
      }
      final p = await Cloud.client
          .from('profiles')
          .select('nama, role, outlet, aktif')
          .eq('id', uid)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));
      final role = p == null ? '' : '${p['role'] ?? ''}';
      if (p == null ||
          p['aktif'] == false ||
          (role != 'karyawan' && role != 'develop')) {
        Cloud.forget();
        await Cloud.client.auth.signOut(scope: SignOutScope.local);
        return null;
      }
      final d = await Db.db;
      final hash = hashPw(password);
      // Cari akun lokal yang sama (huruf besar/kecil tidak dibedakan) supaya
      // tidak terbentuk akun ganda.
      final semua = await d.query('users', columns: ['username']);
      String? ada;
      for (final r in semua) {
        final un = (r['username'] ?? '') as String;
        if (cloudKey(un) == cloudKey(username)) {
          ada = un;
          break;
        }
      }
      if (ada != null) {
        await d.update('users', {'password': hash, 'pw_plain': password},
            where: 'username=?', whereArgs: [ada]);
        return await Db.login(ada, password);
      }
      await d.insert('users', {
        'name': '${p['nama'] ?? username}',
        'username': username,
        'password': hash,
        'pw_plain': password,
        'role': role,
        'outlet': '${p['outlet'] ?? ''}',
      });
      return await Db.login(username, password);
    } catch (e) {
      debugPrint('Login via cloud gagal: $e');
      Cloud.forget();
      return null;
    }
  }

  /// Ganti password akun yang sedang masuk di cloud juga.
  /// Mengembalikan pesan kalau cloud belum bisa diperbarui, null kalau berhasil.
  static Future<String?> changeOwnPassword(String newPw) async {
    final me = (Session.user?['username'] ?? '') as String;
    if (me.isEmpty) {
      return null;
    }
    if (!Cloud.ready) {
      return null;
    }
    if (!Cloud.signedIn || Cloud.email != cloudEmail(me)) {
      return 'Cloud belum diperbarui (perangkat belum tersambung ke cloud). '
          'Minta Develop mereset password agar cloud ikut berubah.';
    }
    try {
      await Cloud.client.auth.updateUser(UserAttributes(password: newPw));
      Cloud.setPassword(newPw);
      return null;
    } on AuthException catch (e) {
      // password baru sama dengan yang sudah ada di cloud: sudah sinkron
      if (e.code == 'same_password' ||
          e.message.toLowerCase().contains('different from the old')) {
        return null;
      }
      return 'Cloud belum diperbarui: ${e.message}';
    } catch (_) {
      return 'Cloud belum diperbarui (cek koneksi internet). '
          'Minta Develop mereset password agar cloud ikut berubah.';
    }
  }
}
