import 'dart:async';
import 'package:flutter/material.dart';
import 'glass.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sync_service.dart';

/// Halaman "Sinkron Cloud" (khusus Develop): masuk ke akun Supabase untuk
/// perangkat ini, lihat status, dan sinkronkan sekarang.
class CloudPage extends StatefulWidget {
  const CloudPage({super.key});
  @override
  State<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends State<CloudPage> {
  final _email = TextEditingController();
  final _pw = TextEditingController();
  bool _loading = false;
  bool _hide = true;
  String? _err;
  int _pending = 0;
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _refresh();
    SyncService.busy.addListener(_onBusy);
    if (Cloud.ready) {
      _sub = Cloud.client.auth.onAuthStateChange.listen((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    SyncService.busy.removeListener(_onBusy);
    _sub?.cancel();
    _email.dispose();
    _pw.dispose();
    super.dispose();
  }

  void _onBusy() {
    if (!SyncService.busy.value) _refresh();
  }

  Future<void> _refresh() async {
    final n = await SyncService.pendingCount();
    if (mounted) setState(() => _pending = n);
  }

  Future<void> _login() async {
    if (_email.text.trim().isEmpty || _pw.text.isEmpty) {
      setState(() => _err = 'Isi email dan password.');
      return;
    }
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      await Cloud.signIn(_email.text, _pw.text);
      _pw.clear();
      SyncService.sync();
    } on AuthException catch (e) {
      _err = 'Gagal masuk: ${e.message}';
    } catch (e) {
      _err = 'Gagal masuk (cek koneksi internet): $e';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Keluar dari akun cloud?'),
        content: const Text(
            'Data di perangkat ini tetap aman, tetapi tidak akan disinkronkan sampai Anda masuk lagi.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Keluar')),
        ],
      ),
    );
    if (ok != true) return;
    await Cloud.signOut();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => glassBata(context, _buildBody(context));

  Widget _buildBody(BuildContext context) {
    final cs = glassScheme(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        GlassCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.cloud_sync_outlined, color: cs.primary),
                  const SizedBox(width: 10),
                  const Text('Sinkron Cloud',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                Text(
                  'Data kasir tetap disimpan di perangkat (jalan tanpa internet) '
                  'dan dikirim ke cloud otomatis saat ada internet.',
                  style: TextStyle(color: cs.outline),
                ),
                const SizedBox(height: 16),
                if (!Cloud.ready)
                  Text(
                      'Cloud belum siap. Pastikan paket supabase_flutter sudah terpasang dan aplikasi dijalankan ulang.',
                      style: TextStyle(color: cs.error))
                else if (!Cloud.signedIn)
                  ..._loginForm(cs)
                else
                  ..._status(cs),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _loginForm(ColorScheme cs) => [
        const Text('Masuk dengan akun Develop (akun Supabase)',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
              labelText: 'Email', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _pw,
          obscureText: _hide,
          onSubmitted: (_) => _login(),
          decoration: InputDecoration(
            labelText: 'Password',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
        if (_err != null) ...[
          const SizedBox(height: 8),
          Text(_err!, style: TextStyle(color: cs.error)),
        ],
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _loading ? null : _login,
            child: _loading
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Masuk'),
          ),
        ),
      ];

  List<Widget> _status(ColorScheme cs) => [
        Row(children: [
          const Icon(Icons.verified_user_outlined, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text('Masuk sebagai ${Cloud.email ?? '-'}',
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 12),
        ValueListenableBuilder<String>(
          valueListenable: SyncService.status,
          builder: (c, s, _) => Text('Status: $s'),
        ),
        const SizedBox(height: 4),
        ValueListenableBuilder<DateTime?>(
          valueListenable: SyncService.lastOk,
          builder: (c, t, _) => Text(t == null
              ? 'Terakhir sukses: -'
              : 'Terakhir sukses: ${DateFormat('dd/MM/yyyy HH:mm:ss').format(t)}'),
        ),
        const SizedBox(height: 4),
        Text('Menunggu dikirim: $_pending perubahan'),
        ValueListenableBuilder<List<String>>(
          valueListenable: SyncService.errors,
          builder: (c, list, _) => list.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.errorContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SelectableText(
                      'Masalah:\n${list.take(8).join('\n')}',
                      style: TextStyle(color: cs.error, fontSize: 12),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: ValueListenableBuilder<bool>(
              valueListenable: SyncService.busy,
              builder: (c, b, _) => FilledButton.icon(
                onPressed: b ? null : () => SyncService.sync(),
                icon: b
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync),
                label: Text(b ? 'Menyinkronkan...' : 'Sinkronkan sekarang'),
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(onPressed: _logout, child: const Text('Keluar')),
        ]),
      ];
}
