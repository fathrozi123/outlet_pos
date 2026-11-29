import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'admin.dart';
import 'closing.dart';
import 'cloud_page.dart';
import 'db.dart';
import 'glass.dart';
import 'held.dart';
import 'login.dart';
import 'pages.dart';
import 'pos.dart';
import 'prefs.dart';
import 'rekapitulasi.dart';
import 'report_pegawai.dart';
import 'scope.dart';
import 'stok.dart';

class _Entry {
  final String id, label;
  final IconData icon;
  final List<_Entry> kids;
  const _Entry(this.id, this.label, this.icon, [this.kids = const []]);
}

const _karyawanMenu = [
  _Entry('transaksi', 'Transaksi', Icons.point_of_sale_rounded),
  _Entry('riwayat', 'Riwayat Transaksi', Icons.receipt_long_rounded),
  _Entry('closing', 'Modal & Sinkronisasi', Icons.sync_alt_rounded),
  _Entry('stok', 'Stok Kemasan', Icons.inventory_2_outlined),
  _Entry('pengaturan', 'Pengaturan', Icons.settings_outlined),
];

const _developMenu = [
  _Entry('dashboard', 'Dashboard', Icons.dashboard_rounded),
  _Entry('laporan', 'Laporan', Icons.assessment_outlined, [
    _Entry('ringkasan', 'Ringkasan Penjualan', Icons.bar_chart_rounded),
    _Entry('tren', 'Tren Produk', Icons.trending_up_rounded),
    _Entry('pegawai', 'Laporan Pegawai', Icons.badge_outlined),
    _Entry('absensi', 'Laporan Absensi', Icons.fact_check_outlined),
  ]),
  _Entry('rekapitulasi', 'Rekapitulasi', Icons.calculate_outlined, [
    _Entry('beban', 'Beban', Icons.receipt_outlined),
    _Entry('modal', 'Modal', Icons.account_balance_wallet_outlined),
  ]),
  _Entry('riwayat', 'Riwayat Transaksi', Icons.receipt_long_rounded),
  _Entry('katalog', 'Katalog Produk', Icons.inventory_2_outlined),
  _Entry('inventaris', 'Inventaris', Icons.warehouse_outlined),
  _Entry('outlet', 'Outlet', Icons.storefront_rounded),
  _Entry('staf', 'Akun & Pegawai', Icons.group_outlined),
  _Entry('target', 'Target & Stok Kemasan', Icons.flag_outlined),
  _Entry('cloud', 'Sinkron Cloud', Icons.cloud_sync_outlined),
  _Entry('pengaturan', 'Pengaturan', Icons.settings_outlined),
];

/// Menu admin (Admin / SPV / Mitra): sama dengan Develop, tanpa Outlet dan
/// Akun & Pegawai.
final _adminMenu = [
  for (final e in _developMenu)
    if (e.id != 'outlet' && e.id != 'staf' && e.id != 'cloud') e
];

List<_Entry> get _menuNow => Session.isDevelop
    ? _developMenu
    : (Session.isAdmin ? _adminMenu : _karyawanMenu);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  bool? openPref; // pilihan pengguna untuk sidebar (layar lebar)

  // Sorotan menu aktif yang meluncur (sidebar terbuka)
  final GlobalKey _hlStackKey = GlobalKey();
  final ValueNotifier<Rect?> _hlRect = ValueNotifier<Rect?>(null);
  final ValueNotifier<int> _relayout = ValueNotifier<int>(0);
  Object? _hlOwner;
  bool _gone = false; // true setelah dispose: abaikan callback yang terlambat

  // Efek Dock + lingkaran aktif meluncur (pil ikon)
  final ValueNotifier<double?> _dockY = ValueNotifier<double?>(null);
  int _pillIdx = 0;

  void _onNavRect(Object token, Rect r) {
    if (_gone) return;
    _hlOwner = token;
    if (_hlRect.value != r) _hlRect.value = r;
  }

  void _onNavGone(Object token) {
    if (_gone) return;
    if (_hlOwner == token) {
      _hlOwner = null;
      _hlRect.value = null;
    }
  }

  /// Submenu membuka/menutup menggeser item di bawahnya: hitung ulang posisi
  /// sorotan selama animasi berlangsung.
  void _pokeLayout() {
    _relayout.value++;
    for (final ms in const [100, 200, 320]) {
      Future.delayed(Duration(milliseconds: ms), () {
        if (mounted) _relayout.value++;
      });
    }
  }

  bool open = true; // lebar sidebar dibuka/ditutup (layar lebar)
  bool wide = true; // layar lebar -> sidebar tetap; sempit -> drawer
  bool lbl = true; // tampilkan label menu (ikut lebar sidebar saat animasi)
  late String cur = Session.isAdmin ? 'dashboard' : 'transaksi';
  Timer? _lockT;
  int _ver =
      0; // dinaikkan saat daftar outlet mitra berubah -> halaman dimuat ulang

  @override
  void initState() {
    super.initState();
    // Cek langganan tiap 30 detik: akun yang langganannya habis langsung
    // dikeluarkan dan terkunci.
    _lockT = Timer.periodic(const Duration(seconds: 30), (_) => _checkLock());
  }

  @override
  void dispose() {
    _lockT?.cancel();
    _gone = true;
    _hlRect.dispose();
    _relayout.dispose();
    _dockY.dispose();
    super.dispose();
  }

  Future<void> _checkLock() async {
    if (Session.user == null) return;
    final r = await Db.q('SELECT * FROM users WHERE id=?', [Session.id]);
    if (!mounted || Session.user == null) return;
    if (r.isEmpty) {
      Session.notice = 'Akun tidak ditemukan.';
      _logout();
      return;
    }
    Session.user = r.first;
    Session.tick.value++; // segarkan pemberitahuan langganan di Dashboard
    final lock = await Db.lockReason(r.first);
    if (lock != null) {
      Session.notice = lock;
      _logout();
      return;
    }
    // outlet milik mitra bisa diubah Develop kapan saja
    final before = Scope.mine?.join('|');
    await Scope.load();
    if (mounted && before != Scope.mine?.join('|')) {
      AdminScope.reloadOutlets();
      setState(() => _ver++);
    }
  }

  void _logout() {
    Session.user = null;
    Scope.mine = null;
    AdminScope
        .reset(); // pilihan outlet admin tidak terbawa ke login berikutnya
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  void _go(String id) {
    setState(() => cur = id);
    if (!wide) Navigator.pop(context); // tutup drawer
  }

  String _titleOf(String id) {
    if (id == 'akun') return 'Akun';
    for (final e in _menuNow) {
      if (e.id == id) return e.label;
      for (final k in e.kids) {
        if (k.id == id) return k.label;
      }
    }
    return '';
  }

  /// Bilah pilihan outlet tampil di semua halaman admin, kecuali
  /// Pengaturan dan Akun (yang tidak terkait data outlet).
  bool get _showScope =>
      Session.isAdmin && cur != 'pengaturan' && cur != 'akun' && cur != 'cloud';

  /// Isi halaman. Kuncinya memuat outlet terpilih, jadi begitu admin memilih
  /// outlet lain, halaman yang sedang terbuka dibangun ulang dengan data outlet itu.
  Widget _content() => Column(children: [
        if (_showScope) const ScopeBar(),
        Expanded(
          child: _pageTransition(
            ValueListenableBuilder<String>(
              valueListenable: AdminScope.outlet,
              builder: (_, o, __) => KeyedSubtree(
                key: ValueKey(
                    '$cur|${Session.isAdmin ? o : ''}|${Session.isAdmin ? AdminScope.groupId : 0}|$_ver'),
                child: _page(),
              ),
            ),
          ),
        ),
      ]);

  /// Pindah menu (Zoom & Fade): halaman baru muncul perlahan dari transparan
  /// sambil membesar sedikit ke ukuran penuh, seperti membuka jendela aplikasi
  /// di macOS. Halaman lama langsung hilang supaya tidak ada dua halaman berat
  /// sekaligus. Mengikuti pengaturan "kurangi animasi" milik perangkat.
  Widget _pageTransition(Widget child) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 420),
      reverseDuration: Duration.zero,
      // melambat halus di akhir, tanpa memantul
      switchInCurve: const Cubic(0.16, 1.0, 0.3, 1.0),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (c, anim) => FadeTransition(
        opacity: anim.drive(
          CurveTween(curve: const Interval(0.0, 0.7, curve: Curves.easeOut)),
        ),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
          alignment: Alignment.center,
          child: c,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(cur), child: child),
    );
  }

  Widget _page() {
    switch (cur) {
      case 'transaksi':
        return const PosPage();
      case 'riwayat':
        return const HistoryPage();
      case 'closing':
        return const ClosingPage();
      case 'stok':
        return const StokKemasanPage();
      case 'pengaturan':
        return SettingsPage(onLogout: _logout);
      case 'akun':
        return AccountPage(onLogout: _logout);
      case 'dashboard':
        return const AdminDashboard();
      case 'ringkasan':
        return const ReportSummary();
      case 'tren':
        return const ReportTrend();
      case 'pegawai':
        return const ReportPegawai();
      case 'absensi':
        return const ReportAttendance();
      case 'beban':
        return const BebanPage();
      case 'modal':
        return const ModalPage();
      case 'katalog':
        return const CatalogPage();
      case 'inventaris':
        return const InventoryPage();
      case 'staf':
        return Session.isDevelop ? const StaffPage() : const SizedBox();
      case 'target':
        return const TargetPage();
      case 'outlet':
        return Session.isDevelop ? const OutletPage() : const SizedBox();
      case 'cloud':
        return Session.isDevelop ? const CloudPage() : const SizedBox();
    }
    return const SizedBox();
  }

  Widget _avatarWidget(ColorScheme cs, {required double radius}) {
    final pp = Session.user?['photo_path'] as String?;
    final has = !kIsWeb && pp != null && pp.isNotEmpty && File(pp).existsSync();
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white,
        foregroundColor: cs.primary,
        backgroundImage: has ? FileImage(File(pp)) : null,
        child: has
            ? null
            : Text(
                Session.name.isEmpty ? '?' : Session.name[0].toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: radius * 0.85,
                ),
              ),
      ),
    );
  }

  Widget _nav(String id, String label, IconData icon,
      {double indent = 0, VoidCallback? onTap}) {
    final sel = cur == id;
    final cs = Theme.of(context).colorScheme;
    const dur = Duration(milliseconds: 220);
    final fg = sel
        ? merahInk(context, cs.primary)
        : glassInk(context, const Color(0xFF6B5555), const Color(0xFFD5D8E2));

    // warna ikon berpindah halus, bukan berubah mendadak
    final iconW = TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: fg),
      duration: dur,
      builder: (_, c, __) => Icon(icon, size: 22, color: c),
    );

    // Latar menu aktif digambar satu lapisan terpisah (_NavHighlight) yang
    // meluncur ke item terpilih; _NavSlot melaporkan posisi item ini.
    Widget box(Widget child) => _NavSlot(
          selected: sel,
          stackKey: _hlStackKey,
          relayout: _relayout,
          onRect: _onNavRect,
          onGone: _onNavGone,
          child: Material(
            type: MaterialType.transparency,
            child: _Lift(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onTap ?? () => _go(id),
                child: child,
              ),
            ),
          ),
        );

    if (!lbl) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Tooltip(
          message: label,
          preferBelow: false,
          child: box(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(child: iconW),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(10 + indent, 3, 10, 3),
      child: box(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            iconW,
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: dur,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: sel
                      ? merahInk(context, cs.primary)
                      : glassInk(context, const Color(0xFF2B1B1B)),
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 14,
                ),
                child: Text(label),
              ),
            ),
            // titik penanda muncul membesar dari kecil
            AnimatedScale(
              scale: sel ? 1 : 0,
              duration: dur,
              curve: Curves.easeOutBack,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _tile(_Entry e) {
    if (e.kids.isEmpty) return [_nav(e.id, e.label, e.icon)];
    if (!lbl) {
      return [
        _nav(e.id, e.label, e.icon,
            onTap: () => setState(() => openPref = true))
      ];
    }
    final cs = Theme.of(context).colorScheme;
    final hasActiveChild = e.kids.any((k) => k.id == cur);
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: Icon(
              e.icon,
              size: 22,
              color: hasActiveChild
                  ? merahInk(context, cs.primary)
                  : glassInk(context, const Color(0xFF6B5555),
                      const Color(0xFFD5D8E2)),
            ),
            title: Text(
              e.label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: hasActiveChild ? FontWeight.w700 : FontWeight.w500,
                color: hasActiveChild
                    ? merahInk(context, cs.primary)
                    : glassInk(context, const Color(0xFF2B1B1B)),
              ),
            ),
            initiallyExpanded: hasActiveChild,
            onExpansionChanged: (_) => _pokeLayout(),
            childrenPadding: const EdgeInsets.only(bottom: 4),
            children: [
              for (final k in e.kids) _nav(k.id, k.label, k.icon, indent: 12)
            ],
          ),
        ),
      )
    ];
  }

  Widget _sidebarBody() {
    final menu = _menuNow;
    final cs = Theme.of(context).colorScheme;
    // halaman di luar daftar menu (mis. Akun): sembunyikan sorotan
    final inMenu =
        menu.any((e) => e.id == cur || e.kids.any((k) => k.id == cur));
    if (!inMenu && _hlRect.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_gone) {
          _hlOwner = null;
          _hlRect.value = null;
        }
      });
    }
    return LayoutBuilder(builder: (context, box) {
      lbl = box.maxWidth > 150;
      return ClipRect(
        child: Column(children: [
          // Kepala sidebar merah: tombol buka-tutup + akun
          Container(
            margin:
                Prefs.kaca.value ? const EdgeInsets.fromLTRB(8, 8, 8, 0) : null,
            clipBehavior: Prefs.kaca.value ? Clip.antiAlias : Clip.none,
            decoration: BoxDecoration(
              borderRadius: Prefs.kaca.value ? BorderRadius.circular(22) : null,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [cs.primary, cs.secondary],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide)
                  Align(
                    alignment: lbl ? Alignment.centerRight : Alignment.center,
                    child: Padding(
                      padding: EdgeInsets.only(
                          right: lbl ? 8 : 0, top: 4, bottom: 2),
                      child: IconButton(
                        tooltip: open ? 'Tutup Sidebar' : 'Buka Sidebar',
                        // Tema Kaca latar Putih: tombol buka-tutup hitam
                        color: (Prefs.kaca.value &&
                                Prefs.kacaLatar.value == 'perak')
                            ? Colors.black
                            : Colors.white,
                        icon: Icon(open
                            ? Icons.menu_open_rounded
                            : Icons.menu_rounded),
                        onPressed: () => setState(() => openPref = !open),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 8),
                InkWell(
                  onTap: () => _go('akun'),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: lbl ? 14 : 6, vertical: lbl ? 12 : 8),
                    child: lbl
                        ? Row(children: [
                            _avatarWidget(cs, radius: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    Session.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      Session.isAdmin
                                          ? Session.roleLabel
                                          : 'Karyawan • ${Session.outlet}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded,
                                size: 18, color: Colors.white70),
                          ])
                        : Tooltip(
                            message:
                                '${Session.name} (${Session.isAdmin ? Session.roleLabel : Session.outlet})',
                            child: Center(
                              child: _avatarWidget(cs, radius: 17),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Stack(
                key: _hlStackKey,
                children: [
                  _NavHighlight(
                    rect: _hlRect,
                    glass: Prefs.kaca.value,
                    color: cs.primaryContainer,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (final e in menu) ..._tile(e)],
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          _nav('keluar', 'Keluar', Icons.logout_rounded, onTap: _logout),
          const SizedBox(height: 8),
        ]),
      );
    });
  }

  static const Color _pillIcon = Color(0xFF5A3A3A);

  /// Sidebar tertutup bergaya kaca: pil vertikal berisi tombol ikon bulat.
  /// Ikon membesar bertahap mendekati kursor (efek Dock), dan lingkaran menu
  /// aktif meluncur ke menu yang dipilih.
  Widget _pillRail() {
    lbl = false;
    final menu = _menuNow;
    final cs = Theme.of(context).colorScheme;
    final idx =
        menu.indexWhere((e) => cur == e.id || e.kids.any((k) => k.id == cur));
    if (idx >= 0) _pillIdx = idx;
    const slot = 60.0; // tinggi satu tombol (48 + 12)
    Widget divider() => Container(
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 20),
          height: 1,
          color: cs.primary.withValues(alpha: 0.18),
        );
    return GlassPanel(
      radius: 38,
      mac: true,
      strength: 1.25,
      blur: 18,
      child: Material(
        type: MaterialType.transparency,
        child: GlassDockScope(
          y: _dockY,
          child: MouseRegion(
            onHover: (e) {
              if (!_gone) _dockY.value = e.position.dy;
            },
            onExit: (_) {
              if (!_gone) _dockY.value = null;
            },
            child: Column(children: [
              const SizedBox(height: 8),
              GlassBubbleButton(
                icon: Icons.menu_rounded,
                tooltip: 'Buka Sidebar',
                iconColor:
                    glassInk(context, _pillIcon, const Color(0xEBFFFFFF)),
                onTap: () => setState(() => openPref = true),
              ),
              divider(),
              Expanded(
                child: SingleChildScrollView(
                  child: Stack(
                    children: [
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 340),
                        curve: const Cubic(0.2, 0.9, 0.3, 1.0),
                        left: 0,
                        right: 0,
                        top: _pillIdx * slot + 6,
                        height: 48,
                        child: Center(
                          child: AnimatedOpacity(
                            opacity: idx >= 0 ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: cs.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: cs.primary.withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Column(children: [
                        for (final e in menu)
                          GlassBubbleButton(
                            icon: e.icon,
                            tooltip: e.label,
                            iconColor: glassInk(
                                context, _pillIcon, const Color(0xEBFFFFFF)),
                            selectedFill: cs.primary,
                            selectedIconColor: Colors.white,
                            paintSelection: false,
                            selected:
                                cur == e.id || e.kids.any((k) => k.id == cur),
                            // menu bersubmenu: buka sidebar agar submenunya terlihat
                            onTap: e.kids.isEmpty
                                ? () => _go(e.id)
                                : () => setState(() => openPref = true),
                          ),
                      ]),
                    ],
                  ),
                ),
              ),
              divider(),
              GlassBubbleButton(
                icon: Icons.logout_rounded,
                tooltip: 'Keluar',
                iconColor:
                    glassInk(context, _pillIcon, const Color(0xEBFFFFFF)),
                onTap: _logout,
              ),
              GlassBubbleButton(
                tooltip: Session.name,
                selected: cur == 'akun',
                selectedFill: cs.primary,
                onTap: () => _go('akun'),
                child: _avatarWidget(cs, radius: 16),
              ),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Prefs.kaca, Prefs.kacaLatar]),
        builder: (_, __) => _shell(context, Prefs.kaca.value),
      );

  /// Di latar Merah, isi halaman ditaruh di satu panel kaca marun tembus
  /// pandang: gambar merah tetap terlihat di baliknya, dan teks putih di atasnya
  /// terbaca jelas.
  Widget _framed(Widget c) => GlassPanel(
        radius: 24,
        mac: true,
        strength: 1.0,
        blur: 22,
        child: Material(type: MaterialType.transparency, child: c),
      );

  Widget _shell(BuildContext context, bool glass) {
    final bata = glass && Prefs.kacaLatar.value == 'bata';
    final w = MediaQuery.of(context).size.width;
    wide = w >= 700;
    open = openPref ?? (w >= 1000);
    final bg = Theme.of(context).colorScheme.surfaceContainerLow;
    final content = _content();

    if (!wide) {
      // HP / layar sempit: menu jadi drawer (geser dari kiri / tombol menu)
      lbl = true;
      return Scaffold(
        appBar: AppBar(
          backgroundColor: glass ? Colors.transparent : null,
          flexibleSpace: glass ? const GlassAppBarBackground() : null,
          title: Text(
            _titleOf(cur),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          actions: [
            // Transaksi: simpan pesanan, di sebelah nama outlet
            if (cur == 'transaksi') const HeldButton(color: Colors.white),
            if (!Session.isAdmin && Session.outlet.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.storefront_rounded,
                            size: 14, color: Colors.white),
                        const SizedBox(width: 5),
                        Text(
                          Session.outlet,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        drawer: glass
            ? Drawer(
                backgroundColor: Colors.transparent,
                elevation: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
                    child: GlassPanel(
                      radius: 26,
                      mac: true,
                      strength: 1.5,
                      child: Material(
                        type: MaterialType.transparency,
                        child: _sidebarBody(),
                      ),
                    ),
                  ),
                ),
              )
            : Drawer(
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.horizontal(right: Radius.circular(24)),
                ),
                child: SafeArea(child: _sidebarBody()),
              ),
        body: SafeArea(
          child: bata
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                  child: _framed(content),
                )
              : content,
        ),
      );
    }
    if (glass) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: open ? 260 : 76,
                // terbuka: panel kaca dengan label; tertutup: pil ikon bulat
                child: open
                    ? GlassPanel(
                        radius: 28,
                        mac: true,
                        strength: 1.15,
                        child: Material(
                          type: MaterialType.transparency,
                          child: _sidebarBody(),
                        ),
                      )
                    : _pillRail(),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: bata
                    ? _framed(content)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: content,
                      ),
              ),
            ]),
          ),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Row(children: [
          // Material (bukan Container berwarna) agar efek sentuh ListTile terlihat
          Material(
            color: bg,
            child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: open ? 260 : 72,
                child: _sidebarBody()),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: content),
        ]),
      ),
    );
  }
}

/// Melaporkan posisi item menu terpilih (relatif ke Stack daftar menu) agar
/// sorotan bisa meluncur ke sana.
class _NavSlot extends StatefulWidget {
  final bool selected;
  final GlobalKey stackKey;
  final Listenable relayout;
  final void Function(Object token, Rect rect) onRect;
  final void Function(Object token) onGone;
  final Widget child;
  const _NavSlot({
    required this.selected,
    required this.stackKey,
    required this.relayout,
    required this.onRect,
    required this.onGone,
    required this.child,
  });

  @override
  State<_NavSlot> createState() => _NavSlotState();
}

class _NavSlotState extends State<_NavSlot> {
  final Object _token = Object();

  @override
  void initState() {
    super.initState();
    widget.relayout.addListener(_schedule);
  }

  @override
  void dispose() {
    widget.relayout.removeListener(_schedule);
    if (widget.selected) {
      final cb = widget.onGone;
      final t = _token;
      // ditunda: tidak boleh mengubah state saat pohon widget dibongkar
      WidgetsBinding.instance.addPostFrameCallback((_) => cb(t));
    }
    super.dispose();
  }

  void _schedule() {
    if (!widget.selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  void _report() {
    if (!mounted || !widget.selected) return;
    final box = context.findRenderObject();
    final stack = widget.stackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || stack is! RenderBox) return;
    if (!box.attached || !stack.attached || !box.hasSize) return;
    final tl = box.localToGlobal(Offset.zero, ancestor: stack);
    widget.onRect(_token, tl & box.size);
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    return widget.child;
  }
}

/// Latar menu aktif: satu lapisan yang meluncur halus dari menu lama ke menu
/// baru (seperti Pengaturan Sistem di macOS).
class _NavHighlight extends StatefulWidget {
  final ValueNotifier<Rect?> rect;
  final bool glass;
  final Color color;
  const _NavHighlight({
    required this.rect,
    required this.glass,
    required this.color,
  });

  @override
  State<_NavHighlight> createState() => _NavHighlightState();
}

class _NavHighlightState extends State<_NavHighlight> {
  Rect? _rect;
  Rect? _last;
  bool _animate = false;

  @override
  void initState() {
    super.initState();
    _rect = widget.rect.value;
    _last = _rect;
    widget.rect.addListener(_on);
  }

  @override
  void dispose() {
    widget.rect.removeListener(_on);
    super.dispose();
  }

  void _on() {
    final r = widget.rect.value;
    setState(() {
      // meluncur hanya bila sebelumnya sudah ada sorotan; kemunculan pertama
      // langsung di tempat (hanya memudar masuk)
      _animate = _rect != null && r != null;
      _rect = r;
      if (r != null) _last = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = _rect ?? _last ?? Rect.zero;
    return AnimatedPositioned(
      duration: _animate ? const Duration(milliseconds: 340) : Duration.zero,
      curve: const Cubic(0.2, 0.9, 0.3, 1.0),
      left: g.left,
      top: g.top,
      width: g.width,
      height: g.height,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _rect == null ? 0 : 1,
          duration: const Duration(milliseconds: 200),
          child: DecoratedBox(
            decoration: BoxDecoration(
              // kaca: rona merah lembut (putih di atas latar putih tidak terlihat)
              color: widget.glass
                  ? Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.12)
                  : widget.color,
              border: widget.glass
                  ? Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.2))
                  : null,
              borderRadius: BorderRadius.circular(14),
              boxShadow: widget.glass
                  ? const [
                      BoxShadow(
                        color: Color(0x2697291F),
                        blurRadius: 10,
                        offset: Offset(0, 3),
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
          ),
        ),
      ),
    );
  }
}

/// Efek "terangkat" untuk item menu: saat kursor di atasnya atau disentuh,
/// item naik sedikit, membesar tipis, dan mendapat latar terang berbayangan.
class _Lift extends StatefulWidget {
  final Widget child;
  final double radius;
  const _Lift({required this.child, this.radius = 14});

  @override
  State<_Lift> createState() => _LiftState();
}

class _LiftState extends State<_Lift> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final up = _hover || _down;
    const dur = Duration(milliseconds: 160);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      // Listener tidak ikut berebut gestur: tap pada menu tetap bekerja
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedSlide(
          offset: Offset(0, up ? -0.04 : 0),
          duration: dur,
          curve: Curves.easeOutCubic,
          child: AnimatedScale(
            scale: _down ? 1.025 : (up ? 1.015 : 1.0),
            duration: dur,
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: dur,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: up
                    ? const Color(0xFF97291F).withValues(alpha: 0.07)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(widget.radius),
                boxShadow: up
                    ? const [
                        BoxShadow(
                          color: Color(0x2E97291F),
                          blurRadius: 14,
                          offset: Offset(0, 6),
                        ),
                      ]
                    : const <BoxShadow>[],
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
