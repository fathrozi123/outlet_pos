import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'cloud_account.dart';
import 'cloud_storage.dart';
import 'db.dart';
import 'sync_schema.dart';

/// Data koneksi Supabase. Kedua nilai ini memang aman ditaruh di aplikasi
/// (URL proyek + key publik). JANGAN pernah memasukkan service_role key.
const kSupabaseUrl = 'https://wdczssbhazikdxhlecrv.supabase.co';
const kSupabaseKey = 'sb_publishable_RLhuhK1KvFXXwmDm3CmkrA_4b8MaTMO';

/// Akun cloud (Supabase Auth) untuk perangkat ini.
/// Masuk otomatis memakai username + password kasir (email internal
/// `username@outlet.local` dibuat di belakang layar).
class Cloud {
  static bool ready = false;

  static Future<void> init() async {
    try {
      await Supabase.initialize(url: kSupabaseUrl, anonKey: kSupabaseKey);
      ready = true;
    } catch (e) {
      debugPrint('Supabase init gagal: $e');
    }
  }

  static SupabaseClient get client => Supabase.instance.client;
  static bool get signedIn => ready && client.auth.currentSession != null;
  static String? get email => ready ? client.auth.currentUser?.email : null;

  static Future<void> signIn(String email, String password) async {
    await client.auth
        .signInWithPassword(email: email.trim(), password: password);
  }

  static Future<void> signOut() async {
    await client.auth.signOut();
  }

  // ---- masuk otomatis dari login kasir (kredensial hanya di memori) ----
  static String? _pUser;
  static String? _pPw;
  static bool _signing = false;
  static DateTime _nextTry = DateTime.fromMillisecondsSinceEpoch(0);

  /// Pesan terakhir kalau masuk cloud gagal (untuk ditampilkan di status).
  static String? lastAuthError;

  /// Dipanggil setelah login kasir berhasil. Tidak pernah melempar error.
  /// true = sesi cloud siap. Kalau offline atau akun belum terdaftar di cloud,
  /// dicoba lagi otomatis saat sinkronisasi berikutnya.
  /// [verify] = true memaksa pengecekan password ke server walau sesi cloud
  /// akun yang sama masih tersimpan (dipakai saat login lewat cloud).
  static Future<bool> attach(String username, String password,
      {bool verify = false}) async {
    _pUser = username;
    _pPw = password;
    _nextTry = DateTime.fromMillisecondsSinceEpoch(0);
    return _trySignIn(verify: verify);
  }

  /// Lupakan kredensial yang menunggu (mis. login gagal).
  static void forget() {
    _pUser = null;
    _pPw = null;
  }

  /// Ganti password yang disimpan di memori setelah password diganti.
  static void setPassword(String pw) {
    if (_pUser != null) _pPw = pw;
  }

  /// Dicoba lagi dari sync() kalau belum ada sesi cloud.
  static Future<bool> retrySignIn() async {
    if (_pUser == null || DateTime.now().isBefore(_nextTry)) return false;
    return _trySignIn();
  }

  static Future<bool> _trySignIn({bool verify = false}) async {
    if (!ready || _pUser == null || _pPw == null) return false;
    if (verify) {
      // tunggu proses masuk di latar belakang selesai (maks. 10 detik)
      for (var i = 0; i < 100 && _signing; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    if (_signing) return false;
    _signing = true;
    try {
      final mail = cloudEmail(_pUser!);
      if (!verify && signedIn && client.auth.currentUser?.email == mail) {
        return true;
      }
      await client.auth.signInWithPassword(email: mail, password: _pPw!);
      lastAuthError = null;
      return true;
    } on AuthException catch (e) {
      lastAuthError = e.message;
      // salah password / akun belum terdaftar: jangan dicoba terus-menerus
      _nextTry = DateTime.now().add(const Duration(minutes: 5));
      SyncService.status.value =
          'Belum masuk cloud (${e.message}). Data aman di perangkat.';
      return false;
    } catch (e) {
      lastAuthError = '$e';
      _nextTry = DateTime.now().add(const Duration(seconds: 30));
      return false;
    } finally {
      _signing = false;
    }
  }
}

class _Fk {
  final String col, remote, parent;
  final bool required;
  const _Fk(this.col, this.remote, this.parent, {this.required = true});
}

/// Satu tabel yang disinkronkan. Nama tabel lokal = nama tabel di server.
class _T {
  final String local;
  final List<String> cols; // kolom biasa (nama sama di lokal dan server)
  final List<_Fk> fks; // kolom id lokal (int) <-> uuid induk di server
  final List<String> keyCols; // kosong = kunci uuid (uuid lokal <-> id server)
  final bool push; // false = hanya ditarik dari server
  final bool tomb; // true = penghapusan dikirim ke server
  final Set<String> emptyToNull;
  const _T(
    this.local,
    this.cols, {
    this.fks = const [],
    this.keyCols = const [],
    this.push = true,
    this.tomb = true,
    this.emptyToNull = const {},
  });
  bool get byUuid => keyCols.isEmpty;
}

/// Sinkronisasi dua arah SQLite lokal <-> Supabase.
///  * Kirim: baris dirty=1, selisih stok, dan penghapusan.
///  * Tarik: baris server yang lebih baru dari penanda terakhir.
/// Data lokal yang belum terkirim tidak pernah ditimpa data server.
class SyncService {
  static final status = ValueNotifier<String>('Belum disinkronkan');
  static final lastOk = ValueNotifier<DateTime?>(null);
  static final errors = ValueNotifier<List<String>>(const <String>[]);
  static final busy = ValueNotifier<bool>(false);

  static bool _running = false;
  static bool _started = false;
  static Timer? _timer;
  static StreamSubscription<dynamic>? _conn;
  static StreamSubscription<AuthState>? _auth;

  // Urutan penting: induk lebih dulu daripada anak.
  static const List<_T> _tables = [
    _T('outlet_groups', ['name', 'kind']),
    _T('outlets', ['name', 'sub_required', 'sub_until'],
        fks: [_Fk('group_id', 'group_id', 'outlet_groups', required: false)],
        emptyToNull: {'sub_until'}),
    _T('categories', ['key', 'name', 'sort']),
    _T('products', ['name', 'category', 'active', 'image_path']),
    _T('variants', ['kemasan', 'price'],
        fks: [_Fk('product_id', 'product_id', 'products')]),
    // stok kemasan: hanya ditarik; perubahannya dikirim lewat selisih
    _T('kemasan_stock', ['qty'],
        keyCols: ['outlet', 'kemasan'], push: false, tomb: false),
    _T('transactions', [
      'code',
      'created_at',
      'user_name',
      'outlet',
      'subtotal',
      'discount_pct',
      'discount_amt',
      'total',
      'cash',
      'change_amt',
      'payment',
      'jajan_qty'
    ]),
    _T('transaction_items',
        ['product_name', 'kemasan', 'price', 'qty', 'subtotal', 'note'],
        fks: [_Fk('trx_id', 'trx_id', 'transactions')]),
    _T('expenses',
        ['outlet', 'day', 'amount', 'note', 'user_name', 'created_at']),
    _T('closing', [
      'modal',
      'modal_note',
      'qris_override',
      'transfer',
      'cash_counted',
      'note',
      'updated_by'
    ], keyCols: [
      'outlet',
      'day'
    ]),
    _T(
        'sync_log',
        [
          'outlet',
          'day',
          'created_at',
          'user_name',
          'total',
          'qris',
          'transfer',
          'expected',
          'counted',
          'diff',
          'note',
          'modal',
          'spent',
          'jajan',
          'spent_detail'
        ],
        tomb: false),
    _T('held_orders', [
      'outlet',
      'label',
      'items',
      'qty',
      'total',
      'user_name',
      'created_at'
    ]),
  ];

  /// Panggil sekali dari main() setelah Cloud.init().
  static void start() {
    if (_started) return;
    _started = true;
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => sync());
    try {
      _conn = Connectivity().onConnectivityChanged.listen((_) => sync());
    } catch (e) {
      debugPrint('Connectivity: $e');
    }
    if (Cloud.ready) {
      _auth = Cloud.client.auth.onAuthStateChange.listen((s) {
        if (s.event == AuthChangeEvent.signedIn) sync();
      });
    }
    Future.delayed(const Duration(seconds: 3), sync);
  }

  static void stop() {
    _timer?.cancel();
    _conn?.cancel();
    _auth?.cancel();
    _started = false;
  }

  /// Jumlah perubahan lokal yang belum terkirim.
  static Future<int> pendingCount() async {
    try {
      final d = await Db.db;
      var n = 0;
      for (final t in _tables) {
        if (!t.push) continue;
        final r = await d
            .rawQuery('SELECT COUNT(*) c FROM ${t.local} WHERE dirty<>0');
        n += Sqflite.firstIntValue(r) ?? 0;
      }
      for (final m in ['stock_moves_local', 'kemasan_moves_local']) {
        final r = await d.rawQuery('SELECT COUNT(*) c FROM $m WHERE sent=0');
        n += Sqflite.firstIntValue(r) ?? 0;
      }
      return n;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> sync() async {
    if (_running) return;
    if (!Cloud.signedIn && !await Cloud.retrySignIn()) return;
    _running = true;
    busy.value = true;
    status.value = 'Menyinkronkan...';
    final errs = <String>[];
    try {
      final d = await Db.db;
      await SyncSchema.apply(d);
      await _adopt(d, errs);
      await _freshDevice(d);
      await _uploadLocalImages(d, errs);
      await _push(d, errs);
      await _pull(d, errs);
      await CloudAccounts.push(errs); // Develop: akun pegawai ke cloud
      if (errs.isEmpty) {
        lastOk.value = DateTime.now();
        status.value = 'Tersinkron';
      } else {
        status.value = 'Selesai dengan ${errs.length} masalah';
      }
    } catch (e) {
      if (_offline(e)) {
        status.value = 'Offline: data aman di perangkat, dikirim saat online';
      } else {
        errs.add(_msg(e));
        status.value = 'Gagal: ${_msg(e)}';
      }
    } finally {
      errors.value = errs;
      _running = false;
      busy.value = false;
    }
  }

  // ---------------------------------------------------------------- util

  static bool _offline(Object e) {
    final s = e.toString();
    return s.contains('SocketException') ||
        s.contains('ClientException') ||
        s.contains('Failed host lookup') ||
        s.contains('Network is unreachable') ||
        s.contains('TimeoutException') ||
        s.contains('AuthRetryableFetchException');
  }

  static String _msg(Object e) {
    if (e is PostgrestException) {
      final det = e.details;
      return det == null || '$det'.isEmpty ? e.message : '${e.message} ($det)';
    }
    final s = e.toString();
    return s.length > 160 ? s.substring(0, 160) : s;
  }

  static String _iso(Object? v) {
    final s = (v as String?) ?? '';
    if (s.isEmpty) return DateTime.now().toUtc().toIso8601String();
    return '${s.replaceFirst(' ', 'T')}Z';
  }

  static Future<String?> _meta(Database d, String k) async {
    final r = await d.query('_sync_meta', where: 'key=?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  static Future<void> _setMeta(Database d, String k, String v) async {
    await d.insert('_sync_meta', {'key': k, 'value': v},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // --------------------------------------------- samakan uuid data awal

  /// Data awal (kategori, "Outlet Pusat", dst.) ada di lokal DAN di server
  /// dengan uuid berbeda. Pakai uuid server supaya tidak dobel.
  static Future<void> _adopt(Database d, List<String> errs) async {
    const nat = {
      'outlet_groups': 'name',
      'outlets': 'name',
      'categories': 'key'
    };
    for (final en in nat.entries) {
      final tbl = en.key;
      final col = en.value;
      try {
        final rows = await Cloud.client.from(tbl).select('id, $col');
        await d.transaction((tx) async {
          await tx.execute('UPDATE _sync_flag SET v=1');
          for (final r in rows) {
            final id = r['id'] as String;
            final k = r[col];
            if (k == null) continue;
            await tx.rawUpdate(
                'UPDATE $tbl SET uuid=? WHERE $col=? AND uuid<>? '
                'AND NOT EXISTS (SELECT 1 FROM $tbl x WHERE x.uuid=?)',
                [id, k, id, id]);
          }
          await tx.execute('UPDATE _sync_flag SET v=0');
        });
      } catch (e) {
        if (_offline(e)) rethrow;
        errs.add('$tbl: ${_msg(e)}');
      }
    }
  }

  // ------------------------------------- perangkat baru (belum pernah sinkron)

  /// Aplikasi yang baru dipasang membuat produk contoh. Kalau server sudah
  /// berisi produk dan perangkat ini belum punya transaksi, produk contoh itu
  /// (belum pernah terkirim) dibuang supaya tidak menggandakan data server.
  /// Hanya dijalankan sekali per perangkat.
  static Future<void> _freshDevice(Database d) async {
    if (await _meta(d, 'first_sync_done') != null) return;
    final srv = await Cloud.client.from('products').select('id').limit(1);
    final trx = Sqflite.firstIntValue(
            await d.rawQuery('SELECT COUNT(*) FROM transactions')) ??
        0;
    if (srv.isNotEmpty && trx == 0) {
      await d.transaction((tx) async {
        await tx.execute('UPDATE _sync_flag SET v=1');
        await tx.execute('DELETE FROM variants WHERE dirty=1');
        await tx.execute('DELETE FROM products WHERE dirty=1');
        await tx.execute('DELETE FROM stock_moves_local WHERE sent=0 AND '
            'variant_uuid NOT IN (SELECT uuid FROM variants WHERE uuid IS NOT NULL)');
        await tx.execute(
            "DELETE FROM kemasan_moves_local WHERE sent=0 AND reason='awal'");
        await tx.execute('UPDATE _sync_flag SET v=0');
      });
    }
    await _setMeta(d, 'first_sync_done', DateTime.now().toIso8601String());
  }

  // -------------------------------------------- unggah gambar produk lokal

  /// Gambar yang dipilih di HP/tablet masih berupa file lokal. Saat online,
  /// unggah ke cloud lalu ganti nilainya menjadi `cloud:...` (otomatis ikut
  /// terkirim ke perangkat lain).
  static Future<void> _uploadLocalImages(Database d, List<String> errs) async {
    if (kIsWeb) return;
    final rows = await d.rawQuery(
        "SELECT id, image_path FROM products WHERE image_path IS NOT NULL "
        "AND image_path<>'' AND image_path NOT LIKE 'cloud:%'");
    for (final r in rows) {
      final path = r['image_path'] as String;
      try {
        final f = File(path);
        if (!await f.exists()) continue;
        final dot = path.lastIndexOf('.');
        final ext = dot < 0 ? 'jpg' : path.substring(dot + 1);
        final cp =
            await CloudStorage.upload(await f.readAsBytes(), 'products', ext);
        await d.update('products', {'image_path': cp},
            where: 'id=?', whereArgs: [r['id']]);
        try {
          await f.delete();
        } catch (_) {}
      } catch (e) {
        if (_offline(e)) rethrow;
        errs.add('gambar: ${_msg(e)}');
      }
    }
  }

  // ------------------------------------------------------------- kirim

  static Future<void> _push(Database d, List<String> errs) async {
    for (final t in _tables) {
      if (!t.push) continue;
      try {
        await _pushTable(d, t, errs);
      } catch (e) {
        if (_offline(e)) rethrow;
        errs.add('${t.local}: ${_msg(e)}');
      }
    }
    try {
      await _pushMoves(d, errs);
    } catch (e) {
      if (_offline(e)) rethrow;
      errs.add('stok: ${_msg(e)}');
    }
    try {
      await _pushTombs(d, errs);
    } catch (e) {
      if (_offline(e)) rethrow;
      errs.add('hapus: ${_msg(e)}');
    }
  }

  static String _pushSql(_T t, String exclude) {
    final sel = StringBuffer('SELECT t.rowid AS _rid, t.*');
    final join = StringBuffer();
    for (var i = 0; i < t.fks.length; i++) {
      sel.write(', p$i.uuid AS _fk$i');
      join.write(
          ' LEFT JOIN ${t.fks[i].parent} p$i ON p$i.id=t.${t.fks[i].col}');
    }
    return '$sel FROM ${t.local} t$join WHERE t.dirty=1$exclude '
        'ORDER BY t.rowid LIMIT 200';
  }

  static Map<String, Object?>? _remote(_T t, Map<String, Object?> r) {
    final m = <String, Object?>{};
    if (t.byUuid) {
      m['id'] = r['uuid'];
    } else {
      for (final k in t.keyCols) {
        m[k] = r[k];
      }
    }
    for (final c in t.cols) {
      Object? v = r[c];
      if (v is String && v.isEmpty && t.emptyToNull.contains(c)) v = null;
      // path file lokal tidak berarti di perangkat lain: hanya `cloud:` yang dikirim
      if (c == 'image_path' && !CloudStorage.isCloud(v as String?)) v = null;
      m[c] = v;
    }
    for (var i = 0; i < t.fks.length; i++) {
      final v = r['_fk$i'];
      if (v == null && t.fks[i].required) return null; // yatim: tidak dikirim
      m[t.fks[i].remote] = v;
    }
    return m;
  }

  static Future<void> _upsert(_T t, List<Map<String, Object?>> rows) async {
    await Cloud.client
        .from(t.local)
        .upsert(rows, onConflict: t.byUuid ? 'id' : t.keyCols.join(','));
  }

  static Future<void> _finish(
      Database d, _T t, List<int> ok, List<int> back) async {
    if (ok.isEmpty && back.isEmpty) return;
    await d.transaction((tx) async {
      await tx.execute('UPDATE _sync_flag SET v=1');
      if (ok.isNotEmpty) {
        await tx.execute('UPDATE ${t.local} SET dirty=0 '
            'WHERE dirty=2 AND rowid IN (${ok.join(',')})');
      }
      if (back.isNotEmpty) {
        await tx.execute('UPDATE ${t.local} SET dirty=1 '
            'WHERE dirty=2 AND rowid IN (${back.join(',')})');
      }
      await tx.execute('UPDATE _sync_flag SET v=0');
    });
  }

  static Future<void> _pushTable(Database d, _T t, List<String> errs) async {
    final failed = <int>{};
    for (var round = 0; round < 200; round++) {
      final rows = <Map<String, Object?>>[];
      // ambil sampai 200 baris dirty, tandai dirty=2 ("sedang dikirim")
      await d.transaction((tx) async {
        await tx.execute('UPDATE _sync_flag SET v=1');
        final ex =
            failed.isEmpty ? '' : ' AND t.rowid NOT IN (${failed.join(',')})';
        final got = await tx.rawQuery(_pushSql(t, ex));
        for (final r in got) {
          rows.add(Map<String, Object?>.from(r));
        }
        if (rows.isNotEmpty) {
          final ids = rows.map((r) => r['_rid']).join(',');
          await tx
              .execute('UPDATE ${t.local} SET dirty=2 WHERE rowid IN ($ids)');
        }
        await tx.execute('UPDATE _sync_flag SET v=0');
      });
      if (rows.isEmpty) return;

      final okIds = <int>[];
      final badIds = <int>[];
      try {
        final send = <Map<String, Object?>>[];
        final sendIds = <int>[];
        for (final r in rows) {
          final rid = r['_rid'] as int;
          final m = _remote(t, r);
          if (m == null) {
            okIds.add(rid); // baris yatim: dibersihkan tanpa dikirim
          } else {
            send.add(m);
            sendIds.add(rid);
          }
        }
        if (send.isNotEmpty) {
          try {
            await _upsert(t, send);
            okIds.addAll(sendIds);
          } catch (e) {
            if (_offline(e)) rethrow;
            // satu baris bermasalah jangan menahan yang lain
            for (var i = 0; i < send.length; i++) {
              try {
                await _upsert(t, [send[i]]);
                okIds.add(sendIds[i]);
              } catch (e2) {
                if (_offline(e2)) rethrow;
                badIds.add(sendIds[i]);
                errs.add('${t.local}: ${_msg(e2)}');
              }
            }
          }
        }
      } finally {
        // apa pun yang terjadi, baris yang belum pasti terkirim dikembalikan
        final back = <int>[
          for (final r in rows)
            if (!okIds.contains(r['_rid'] as int)) r['_rid'] as int
        ];
        await _finish(d, t, okIds, back);
      }
      failed.addAll(badIds);
    }
  }

  // ------------------------------------------------- selisih stok & hapus

  static Future<void> _pushMoves(Database d, List<String> errs) async {
    await _pushMoveTable(
        d,
        'stock_moves_local',
        'stock_moves',
        (r) => {
              'id': r['uuid'],
              'variant_id': r['variant_uuid'],
              'delta': r['delta'],
              'reason': r['reason'],
              'created_at': _iso(r['created_at']),
            },
        errs);
    await _pushMoveTable(
        d,
        'kemasan_moves_local',
        'kemasan_stock_moves',
        (r) => {
              'id': r['uuid'],
              'outlet': r['outlet'],
              'kemasan': r['kemasan'],
              'delta': r['delta'],
              'reason': r['reason'],
              'created_at': _iso(r['created_at']),
            },
        errs);
  }

  static Future<void> _pushMoveTable(
      Database d,
      String local,
      String remote,
      Map<String, Object?> Function(Map<String, Object?>) conv,
      List<String> errs) async {
    final failed = <String>[];
    for (var round = 0; round < 200; round++) {
      final ex = failed.isEmpty
          ? ''
          : ' AND uuid NOT IN (${failed.map((_) => '?').join(',')})';
      final rows = await d.query(local,
          where: 'sent=0$ex', whereArgs: failed, limit: 200);
      if (rows.isEmpty) return;
      final okU = <String>[];
      Future<void> send(List<Map<String, Object?>> list) async {
        await Cloud.client.from(remote).upsert([for (final r in list) conv(r)],
            onConflict: 'id', ignoreDuplicates: true);
      }

      try {
        await send(rows);
        okU.addAll([for (final r in rows) r['uuid'] as String]);
      } catch (e) {
        if (_offline(e)) rethrow;
        for (final r in rows) {
          try {
            await send([r]);
            okU.add(r['uuid'] as String);
          } catch (e2) {
            if (_offline(e2)) rethrow;
            failed.add(r['uuid'] as String);
            errs.add('$remote: ${_msg(e2)}');
          }
        }
      }
      if (okU.isNotEmpty) {
        await d.update(local, {'sent': 1},
            where: 'uuid IN (${okU.map((_) => '?').join(',')})',
            whereArgs: okU);
      }
    }
  }

  static Future<void> _pushTombs(Database d, List<String> errs) async {
    final rows = await d.query('_tombstones');
    for (final r in rows) {
      final tbl = r['tbl'] as String;
      final key = r['ukey'] as String;
      _T? t;
      for (final x in _tables) {
        if (x.local == tbl) t = x;
      }
      if (t == null) continue; // tabel lain: ditangani tahap berikutnya
      try {
        if (t.tomb) {
          if (t.byUuid) {
            await Cloud.client
                .from(tbl)
                .update({'deleted': true}).eq('id', key);
          } else if (tbl == 'closing') {
            final p = key.split('|');
            if (p.length == 2) {
              await Cloud.client
                  .from(tbl)
                  .update({'deleted': true})
                  .eq('outlet', p[0])
                  .eq('day', p[1]);
            }
          }
        }
        await d.delete('_tombstones',
            where: 'tbl=? AND ukey=?', whereArgs: [tbl, key]);
      } catch (e) {
        if (_offline(e)) rethrow;
        errs.add('hapus $tbl: ${_msg(e)}');
      }
    }
  }

  // ------------------------------------------------------------- tarik

  static Future<void> _pull(Database d, List<String> errs) async {
    for (final t in _tables) {
      try {
        await _pullTable(d, t);
      } catch (e) {
        if (_offline(e)) rethrow;
        errs.add('tarik ${t.local}: ${_msg(e)}');
      }
    }
  }

  static Future<void> _pullTable(Database d, _T t) async {
    final key = 'pull_${t.local}';
    var cursor = await _meta(d, key);
    var limit = 500;
    String? best = cursor;
    while (true) {
      final base = Cloud.client.from(t.local).select();
      final filtered = cursor == null ? base : base.gte('updated_at', cursor);
      final List<Map<String, dynamic>> rows =
          await filtered.order('updated_at', ascending: true).limit(limit);
      if (rows.isNotEmpty) {
        await _apply(d, t, rows);
        best = rows.last['updated_at'] as String?;
      }
      if (rows.length < limit) break;
      if (best == cursor) {
        limit *= 2; // satu halaman penuh dengan waktu sama: perbesar halaman
      } else {
        cursor = best;
      }
    }
    if (best != null) await _setMeta(d, key, best);
  }

  static Future<void> _apply(
      Database d, _T t, List<Map<String, dynamic>> rows) async {
    await d.transaction((tx) async {
      await tx.execute('UPDATE _sync_flag SET v=1');
      for (final r in rows) {
        try {
          await _applyRow(tx, t, r);
        } catch (e) {
          debugPrint('apply ${t.local}: $e');
        }
      }
      await tx.execute('UPDATE _sync_flag SET v=0');
    });
  }

  static Future<void> _applyRow(
      DatabaseExecutor tx, _T t, Map<String, dynamic> r) async {
    final String where;
    final List<Object?> args;
    if (t.byUuid) {
      where = 'uuid=?';
      args = [r['id']];
    } else {
      where = t.keyCols.map((k) => '$k=?').join(' AND ');
      args = [for (final k in t.keyCols) r[k]];
    }
    final ex =
        await tx.rawQuery('SELECT dirty FROM ${t.local} WHERE $where', args);
    final exists = ex.isNotEmpty;
    var dirty = exists ? ((ex.first['dirty'] as num?) ?? 0).toInt() : 0;
    if (t.local == 'kemasan_stock') dirty = 0; // hanya qty, selalu ikut server

    if (r['deleted'] == true) {
      if (exists) await tx.delete(t.local, where: where, whereArgs: args);
      return;
    }

    final vals = <String, Object?>{};
    for (final c in t.cols) {
      vals[c] = r[c];
    }
    // stok = angka server + selisih lokal yang belum terkirim
    if (t.local == 'variants') {
      final p = await tx.rawQuery(
          'SELECT COALESCE(SUM(delta),0) s FROM stock_moves_local '
          'WHERE variant_uuid=? AND sent=0',
          [r['id']]);
      vals['stock'] = ((r['stock'] as num?) ?? 0).toInt() +
          ((p.first['s'] as num?) ?? 0).toInt();
    } else if (t.local == 'kemasan_stock') {
      final p = await tx.rawQuery(
          'SELECT COALESCE(SUM(delta),0) s FROM kemasan_moves_local '
          'WHERE outlet=? AND kemasan=? AND sent=0',
          [r['outlet'], r['kemasan']]);
      vals['qty'] = ((r['qty'] as num?) ?? 0).toInt() +
          ((p.first['s'] as num?) ?? 0).toInt();
    }

    if (t.local == 'products') {
      final ri = r['image_path'] as String?;
      if (!CloudStorage.isCloud(ri)) {
        // path file lokal dibiarkan; kalau gambar cloud dihapus di server, hapus juga di sini
        vals.remove('image_path');
        if (exists) {
          final cur = await tx.rawQuery(
              'SELECT image_path FROM products WHERE $where', args);
          final lp = cur.isEmpty ? null : cur.first['image_path'] as String?;
          if (CloudStorage.isCloud(lp)) vals['image_path'] = null;
        }
      }
    }

    // perubahan lokal yang belum terkirim menang; hanya stok yang diperbarui
    if (exists && dirty != 0) {
      if (t.local == 'variants') {
        await tx.update('variants', {'stock': vals['stock']},
            where: where, whereArgs: args);
      }
      return;
    }

    for (final fk in t.fks) {
      final pu = r[fk.remote] as String?;
      if (pu == null) {
        if (fk.required) return;
        vals[fk.col] = null;
      } else {
        final p =
            await tx.rawQuery('SELECT id FROM ${fk.parent} WHERE uuid=?', [pu]);
        if (p.isEmpty) return; // induk belum ada di perangkat: dilewati
        vals[fk.col] = p.first['id'];
      }
    }

    vals['dirty'] = 0;
    if (exists) {
      await tx.update(t.local, vals, where: where, whereArgs: args);
    } else {
      if (t.byUuid) {
        vals['uuid'] = r['id'];
      } else {
        for (final k in t.keyCols) {
          vals[k] = r[k];
        }
      }
      await tx.insert(t.local, vals);
    }
  }
}
