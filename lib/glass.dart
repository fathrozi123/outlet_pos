import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'prefs.dart';

/// Memberi tahu semua widget di bawahnya apakah Tema Kaca sedang aktif.
/// Dipakai [GlassCard] supaya otomatis berganti antara Card biasa dan kaca.
class GlassScope extends InheritedWidget {
  final bool glass;

  /// Warna latar kaca: 'perak' (Putih), 'gelap', atau 'bata' (Merah).
  final String latar;

  /// true = mode teks terang (latar Gelap atau Merah): teks/ikon terang,
  /// kaca dibuat lebih bening.
  bool get dark => latar != 'perak';
  const GlassScope({
    super.key,
    required this.glass,
    this.latar = 'perak',
    required super.child,
  });

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScope>()?.glass ?? false;

  /// Tema kaca aktif DAN latarnya gelap.
  static bool darkOf(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<GlassScope>();
    return (s?.glass ?? false) && (s?.dark ?? false);
  }

  /// Tema kaca aktif DAN latarnya Merah (gambar merah-marun).
  static bool bataOf(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<GlassScope>();
    return (s?.glass ?? false) && s?.latar == 'bata';
  }

  @override
  bool updateShouldNotify(GlassScope old) =>
      old.glass != glass || old.latar != latar;
}

/// Warna teks/ikon yang menyesuaikan latar kaca. Di latar terang (atau tema
/// kaca mati) dipakai [light]; di latar kaca gelap dipakai [dark] (terang).
Color glassInk(BuildContext context, Color light,
        [Color dark = const Color(0xFFF2F3F7)]) =>
    GlassScope.darkOf(context) ? dark : light;

/// Warna aksen untuk teks/ikon merah di atas kaca. Biasanya [light] (merah
/// tua), tetapi HANYA di Tema Kaca latar Merah menjadi putih supaya terbaca di
/// atas panel marun. Latar Putih dan Gelap tidak berubah. Tidak butuh
/// BuildContext (membaca Prefs); halaman yang sedang tampil memakai nilai
/// terbaru saat dibangun ulang.
Color glassAccent([Color light = const Color(0xFF97291F)]) =>
    (Prefs.kaca.value && Prefs.kacaLatar.value == 'bata')
        ? Colors.white
        : light;

/// [normal] di semua tampilan, kecuali Tema Kaca latar Merah: [merah]
/// (putih bawaan).
Color merahInk(BuildContext context, Color normal,
        [Color merah = Colors.white]) =>
    GlassScope.bataOf(context) ? merah : normal;

/// Tema Kaca latar Merah: teks, ikon, ListTile, isian, dan tombol garis bawaan
/// di dalam [child] menjadi putih supaya terbaca di atas panel marun. Tampilan
/// lain tidak berubah. Dialog/bottom sheet yang dibuka dari context di atas
/// pembungkus ini tetap memakai tema asli (latarnya hampir putih).
Widget glassBata(BuildContext context, Widget child) {
  if (!GlassScope.bataOf(context)) return child;
  final t = Theme.of(context);
  const putih = Colors.white;
  return Theme(
    data: t.copyWith(
      textTheme: t.textTheme.apply(bodyColor: putih, displayColor: putih),
      iconTheme: t.iconTheme.copyWith(color: putih),
      listTileTheme: t.listTileTheme.copyWith(
        textColor: putih,
        iconColor: putih,
        subtitleTextStyle: const TextStyle(color: Colors.white70),
      ),
      colorScheme: t.colorScheme.copyWith(
        onSurface: putih,
        onSurfaceVariant: Colors.white70,
        outline: Colors.white70,
      ),
      inputDecorationTheme: t.inputDecorationTheme.copyWith(
        fillColor: const Color(0x1AFFFFFF),
        hintStyle: const TextStyle(color: Colors.white54, fontSize: 14),
        labelStyle: const TextStyle(color: Colors.white70),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: (t.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
          foregroundColor: const WidgetStatePropertyAll(putih),
          side: const WidgetStatePropertyAll(
              BorderSide(color: Color(0x66FFFFFF))),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: (t.textButtonTheme.style ?? const ButtonStyle()).copyWith(
          foregroundColor: const WidgetStatePropertyAll(putih),
        ),
      ),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: putih),
      child: child,
    ),
  );
}

/// Gaya teks dari Theme yang menjadi putih di Tema Kaca latar Merah.
TextStyle? glassWh(BuildContext c, TextStyle? st) =>
    GlassScope.bataOf(c) ? st?.copyWith(color: Colors.white) : st;

/// ColorScheme untuk teks/ikon aksen: di Tema Kaca latar Merah aksen, garis
/// tipis, dan teks kesalahan menjadi putih; tampilan lain memakai skema asli.
ColorScheme glassScheme(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  if (!GlassScope.bataOf(context)) return cs;
  return cs.copyWith(
    primary: Colors.white,
    onSurface: Colors.white,
    onSurfaceVariant: Colors.white70,
    outline: Colors.white70,
    outlineVariant: const Color(0x33FFFFFF),
    error: Colors.white,
    errorContainer: const Color(0x33FFFFFF),
  );
}

/// Permukaan panel yang tembus pandang: [light] (putih) biasanya, tetapi di
/// latar kaca gelap menjadi kaca putih tipis supaya teks terang tetap terbaca.
Color glassSurface(BuildContext context, [Color light = Colors.white]) =>
    GlassScope.darkOf(context) ? const Color(0x24FFFFFF) : light;

/// Permukaan padat (dialog, panel samping, halaman penuh): [light] (putih)
/// biasanya, tetapi di latar kaca gelap menjadi arang pekat.
Color glassSolid(BuildContext context, [Color light = Colors.white]) =>
    GlassScope.bataOf(context)
        ? const Color(0xFF3A1014)
        : GlassScope.darkOf(context)
            ? const Color(0xFF1B2030)
            : light;

/// Latar berwarna-warni di belakang semua halaman. Kaca baru terlihat seperti
/// kaca kalau ada sesuatu yang berwarna di belakangnya untuk dibiaskan,
/// jadi latar dibuat hidup (bukan krem polos).
/// Susunan widget selalu sama; hanya isi latarnya yang muncul saat [glass]
/// aktif, supaya menyalakan/mematikan tema tidak mengulang halaman yang
/// sedang dibuka.
class GlassBackground extends StatelessWidget {
  final bool glass;
  final String latar;
  final Widget child;
  const GlassBackground({
    super.key,
    required this.glass,
    this.latar = 'perak',
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GlassScope(
      glass: glass,
      latar: latar,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child:
                glass ? _GlassBackdrop(latar: latar) : const SizedBox.shrink(),
          ),
          child,
        ],
      ),
    );
  }
}

class _GlassBackdrop extends StatelessWidget {
  final String latar;
  const _GlassBackdrop({this.latar = 'perak'});

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary: latar digambar sekali saja, tidak ikut digambar ulang
    // setiap gelembung sentuhan bergerak.
    if (latar == 'bata') return const RepaintBoundary(child: _MerahImage());
    return RepaintBoundary(
      child: CustomPaint(
        painter: _PearlPainter(latar: latar),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Latar Merah: gambar apa pun yang ada di folder `assets/bg/` (utamakan yang
/// namanya memuat "merah"), ditampilkan apa adanya memenuhi layar. Folder itu
/// dipindai lewat AssetManifest, jadi nama dan format berkas (jpg/png/webp)
/// bebas. Warna dasar dipakai selagi gambar dicari/dimuat, dan sebagai cadangan
/// kalau tidak ada gambar.
class _MerahImage extends StatefulWidget {
  const _MerahImage();

  @override
  State<_MerahImage> createState() => _MerahImageState();
}

class _MerahImageState extends State<_MerahImage> {
  static const _dasar = Color(0xFF7E2E32);
  static String? _cache;
  static bool _done = false;

  String? _path;
  bool _siap = false;

  static Future<String?> _temukan() async {
    try {
      final m = await AssetManifest.loadFromAssetBundle(rootBundle);
      final ext = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false);
      final semua = m
          .listAssets()
          .where((a) => a.startsWith('assets/bg/') && ext.hasMatch(a))
          .toList()
        ..sort();
      if (semua.isEmpty) return null;
      return semua.firstWhere((a) => a.toLowerCase().contains('merah'),
          orElse: () => semua.first);
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    if (_done) {
      _path = _cache;
      _siap = true;
    } else {
      _temukan().then((p) {
        _cache = p;
        _done = true;
        if (mounted) {
          setState(() {
            _path = p;
            _siap = true;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const cadangan = SizedBox.expand(
      child: CustomPaint(painter: _PearlPainter(latar: 'bata')),
    );
    return ColoredBox(
      color: _dasar,
      child: SizedBox.expand(
        child: !_siap
            ? null
            : _path == null
                ? cadangan
                : Image.asset(
                    _path!,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (_, __, ___) => cadangan,
                  ),
      ),
    );
  }
}

/// Latar satu warna: putih perak (pearl) yang mulus. Hanya terang-gelapnya
/// yang bermain: cahaya putih lembut di beberapa titik dan bayangan halus di
/// sudut bawah, seperti latar gradasi satu warna pada dashboard kaca. Kaca
/// terlihat karena panelnya lebih terang daripada latar dan karena tepi serta
/// bayangannya. Pecahan lebar/tinggi layar dipakai, jadi mengikuti ukuran
/// layar apa pun. Untuk membuat latar lebih putih atau lebih gelap, ubah tiga
/// warna dasar di bawah.
class _PearlPainter extends CustomPainter {
  final String latar;
  const _PearlPainter({this.latar = 'perak'});

  bool get dark => latar == 'gelap';
  bool get bata => latar == 'bata';

  // cadangan latar merah (dipakai bila gambar aset tidak termuat): marun
  // dengan cahaya mawar yang lebih terang dan sudut yang lebih gelap.
  static const _bata = Color(0xFF7E2E32);
  static const _bataGlow = Color(0xFFB86B69);
  static const _bataDeep = Color(0xFF5C1519);

  // palet terang (putih perak)
  static const _light = Color(0xFFF9FAFB);
  static const _mid = Color(0xFFEEF0F3);
  static const _dark = Color(0xFFDADDE3);
  static const _shade = Color(0xFFBFC4CE);

  // palet gelap (biru-arang): cahaya di titik-titik tertentu memberi kaca
  // sesuatu untuk dibiaskan, sama seperti latar terang.
  static const _nLight = Color(0xFF2B3140);
  static const _nMid = Color(0xFF181C26);
  static const _nDark = Color(0xFF0B0E14);
  static const _nShade = Color(0xFF000000);
  static const _nGlow = Color(0xFF3D4C75);
  static const _nRed = Color(0xFF97291F);

  void _orb(Canvas c, Offset center, double r, Color color) {
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w <= 0 || h <= 0) return;
    final rect = Offset.zero & size;
    final m = math.max(w, h);

    if (bata) {
      canvas.drawRect(rect, Paint()..color = _bata);
      _orb(canvas, Offset(w * 0.85, h * 0.05), m * 0.55,
          _bataGlow.withValues(alpha: 0.45));
      _orb(canvas, Offset(w * 0.75, h * 0.8), m * 0.5,
          _bataGlow.withValues(alpha: 0.35));
      _orb(canvas, Offset(w * 0.1, h * 0.55), m * 0.5,
          _bataDeep.withValues(alpha: 0.50));
      return;
    }

    if (dark) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_nLight, _nMid, _nDark],
            stops: [0.0, 0.55, 1.0],
          ).createShader(rect),
      );
      _orb(canvas, Offset(w, h), m * 0.55, _nShade.withValues(alpha: 0.55));
      _orb(canvas, Offset(0, h), m * 0.40, _nShade.withValues(alpha: 0.40));
      _orb(canvas, Offset(w * 0.18, h * 0.10), m * 0.55,
          _nGlow.withValues(alpha: 0.55));
      _orb(canvas, Offset(w * 0.78, h * 0.45), m * 0.40,
          _nGlow.withValues(alpha: 0.35));
      _orb(canvas, Offset(w * 0.40, h * 0.80), m * 0.32,
          _nRed.withValues(alpha: 0.30));
      return;
    }

    // dasar gradasi putih perak
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_light, _mid, _dark],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // bayangan halus di sudut bawah (memberi kedalaman)
    _orb(canvas, Offset(w, h), m * 0.55, _shade.withValues(alpha: 0.55));
    _orb(canvas, Offset(0, h), m * 0.40, _shade.withValues(alpha: 0.40));

    // cahaya putih lembut di beberapa titik
    _orb(canvas, Offset(w * 0.18, h * 0.10), m * 0.55,
        Colors.white.withValues(alpha: 0.95));
    _orb(canvas, Offset(w * 0.78, h * 0.45), m * 0.40,
        Colors.white.withValues(alpha: 0.75));
    _orb(canvas, Offset(w * 0.40, h * 0.80), m * 0.32,
        Colors.white.withValues(alpha: 0.6));

    // pita cahaya diagonal tipis
    final sheen = Path()
      ..moveTo(w * 0.15, 0)
      ..lineTo(w * 0.45, 0)
      ..lineTo(w * 0.95, h)
      ..lineTo(w * 0.65, h)
      ..close();
    canvas.drawPath(
      sheen,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(sheen.getBounds()),
    );
  }

  @override
  bool shouldRepaint(_PearlPainter old) => old.latar != latar;
}

/// Panel kaca: latar di belakangnya diburamkan dan dibuat lebih pekat
/// warnanya, lalu diberi lapisan kaca tipis (lebih terang di sudut kiri
/// atas), pantulan cahaya di tepi, dan bayangan lembut di LUAR panel.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final double blur;

  /// Warna dasar kaca (hanya warna RGB-nya yang dipakai). Kosong = putih,
  /// atau marun gelap di latar Merah supaya gambar merahnya tetap tampak.
  final Color? tint;

  /// 1.0 = kaca bening. Naikkan (mis. 1.5) untuk panel yang butuh teks lebih
  /// mudah dibaca, turunkan (mis. 0.7) untuk kaca lebih bening.
  final double strength;

  /// Warna tepi khusus (mis. penanda "dipilih"). Kosong = tepi pantulan kaca.
  final Color? borderColor;
  final double borderWidth;
  final bool shadow;

  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 24,
    this.blur = 18,
    this.tint,
    this.strength = 1.0,
    this.borderColor,
    this.borderWidth = 1.2,
    this.shadow = true,
    this.mac = false,
  });

  /// Gaya sidebar macOS: blur lebih kuat, warna di belakang lebih pekat,
  /// lapisan putih rata (tanpa gradasi), dan tepi tipis 1px.
  final bool mac;

  static final ColorFilter _saturateMac = ColorFilter.matrix(_satMatrix(1.9));

  // Latar Merah: kejenuhan hampir tidak dinaikkan, supaya merah tidak
  // menyala berlebihan di balik kaca.
  static final ColorFilter _saturateBata = ColorFilter.matrix(_satMatrix(1.1));

  // Blur dulu, lalu warna di baliknya dipekatkan (seperti kaca sungguhan).
  static final ColorFilter _saturate = ColorFilter.matrix(_satMatrix(1.5));

  static List<double> _satMatrix(double s) {
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final sr = (1 - s) * lr, sg = (1 - s) * lg, sb = (1 - s) * lb;
    return <double>[
      sr + s, sg, sb, 0, 0, //
      sr, sg + s, sb, 0, 0, //
      sr, sg, sb + s, 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }

  Color _a(Color t, double v, double k) =>
      t.withValues(alpha: (v * k).clamp(0.0, 0.95).toDouble());

  @override
  Widget build(BuildContext context) {
    // Latar gelap: lapisan putih dibuat tipis supaya kaca tetap bening dan
    // teks terang di atasnya terbaca jelas (bukan putih pekat + teks putih).
    final dark = GlassScope.darkOf(context);
    // Latar Merah: panel diberi lapisan marun gelap tembus pandang (bukan
    // putih), sehingga gambar merah tetap terlihat di baliknya dan teks putih
    // di atasnya terbaca jelas.
    final bataTint = tint == null && GlassScope.bataOf(context);
    final t = tint ?? (bataTint ? const Color(0xFF2A0508) : Colors.white);
    final k = bataTint ? strength * 0.65 : (dark ? strength * 0.42 : strength);
    final r = BorderRadius.circular(radius);
    final body = ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.compose(
          outer: bataTint ? _saturateBata : (mac ? _saturateMac : _saturate),
          inner: ImageFilter.blur(
              sigmaX: mac ? math.max(blur, 30.0) : blur,
              sigmaY: mac ? math.max(blur, 30.0) : blur,
              tileMode: TileMode.mirror),
        ),
        child: CustomPaint(
          foregroundPainter: _GlassEdgePainter(
              radius: radius,
              color: borderColor ??
                  (mac
                      ? Colors.white.withValues(alpha: dark ? 0.26 : 0.62)
                      : null),
              dark: dark,
              width: mac ? 1.0 : borderWidth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: mac
                    ? [_a(t, 0.52, k), _a(t, 0.40, k)]
                    : [_a(t, 0.55, k), _a(t, 0.30, k), _a(t, 0.38, k)],
                stops: mac ? const [0.0, 1.0] : const [0.0, 0.55, 1.0],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
    if (!shadow) return body;
    return CustomPaint(painter: _GlassShadowPainter(radius), child: body);
  }
}

/// Bayangan hanya di luar bentuk panel, supaya bagian dalam kaca tetap bening
/// (bayangan biasa akan tampak menggelapkan isi kaca).
class _GlassShadowPainter extends CustomPainter {
  final double radius;
  const _GlassShadowPainter(this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rr =
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-80, -80, size.width + 160, size.height + 160))
      ..addRRect(rr);
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(
      rr.shift(const Offset(0, 12)),
      Paint()
        ..color = const Color(0x38202838)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassShadowPainter old) => old.radius != radius;
}

/// Tepi kaca: terang di kiri atas, memudar di tengah, memantul lagi di kanan
/// bawah, ditambah garis kilap tipis di sisi atas.
class _GlassEdgePainter extends CustomPainter {
  final double radius;
  final double width;
  final Color? color;
  final bool dark;
  const _GlassEdgePainter(
      {required this.radius,
      required this.width,
      this.color,
      this.dark = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(
      rect.deflate(width / 2),
      Radius.circular(math.max(0.0, radius - width / 2)),
    );
    // garis tipis kemerahan di tepi luar: memberi "ketebalan" kaca dan
    // membuat tepi tetap terlihat di atas latar putih
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(0.5),
        Radius.circular(math.max(0.0, radius - 0.5)),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = dark ? const Color(0x33FFFFFF) : const Color(0x26323A4A),
    );

    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    if (color != null) {
      edge.color = color!;
    } else {
      edge.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.95),
          Colors.white.withValues(alpha: 0.22),
          Colors.white.withValues(alpha: 0.06),
          Colors.white.withValues(alpha: 0.55),
        ],
        stops: const [0.0, 0.32, 0.68, 1.0],
      ).createShader(rect);
    }
    canvas.drawRRect(rr, edge);

    // kilap tipis di sisi atas
    final x0 = radius * 0.6, x1 = size.width - radius * 0.6;
    if (color == null && x1 - x0 > 8) {
      final hl = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: 0.8),
          Colors.white.withValues(alpha: 0),
        ]).createShader(Rect.fromLTRB(x0, 0, x1, 1));
      canvas.drawLine(Offset(x0, width + 0.5), Offset(x1, width + 0.5), hl);
    }
  }

  @override
  bool shouldRepaint(_GlassEdgePainter old) =>
      old.radius != radius ||
      old.width != width ||
      old.color != color ||
      old.dark != dark;
}

/// Efek "terangkat" seperti tombol sidebar kaca: saat disentuh atau kursor
/// berada di atasnya, [child] naik sedikit, membesar halus, dan mendapat
/// bayangan di bawahnya. Saat Tema Kaca mati, [child] ditampilkan apa adanya.
/// Memakai Listener (bukan GestureDetector) sehingga tap/scroll di dalam
/// [child] tetap bekerja seperti biasa.
class GlassLift extends StatefulWidget {
  final Widget child;

  /// Radius sudut [child], dipakai untuk bentuk bayangan.
  final double radius;

  /// Skala saat kursor melayang (saat ditekan ditambah 0.02).
  final double scale;

  /// false = tanpa bayangan (mis. di daftar yang memotong isinya).
  final bool shadow;
  const GlassLift({
    super.key,
    required this.child,
    this.radius = 18,
    this.scale = 1.04,
    this.shadow = true,
  });

  @override
  State<GlassLift> createState() => _GlassLiftState();
}

class _GlassLiftState extends State<GlassLift> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    if (!GlassScope.of(context)) return widget.child;
    final dark = GlassScope.darkOf(context);
    final active = _hover || _down;
    Widget w = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: (active && widget.shadow)
            ? [
                BoxShadow(
                  color: dark
                      ? Colors.black.withValues(alpha: 0.5)
                      : const Color(0xFF97291F).withValues(alpha: 0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: widget.child,
    );
    w = AnimatedSlide(
      offset: Offset(0, active ? -0.03 : 0),
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      child: w,
    );
    w = AnimatedScale(
      scale: _down ? widget.scale + 0.02 : (_hover ? widget.scale : 1.0),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      child: w,
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: w,
      ),
    );
  }
}

/// Pengganti `Card`: saat Tema Kaca mati tampil sebagai Card biasa (tidak
/// berubah sama sekali), saat menyala tampil sebagai panel kaca yang sedikit
/// "timbul" (membesar halus) ketika disentuh.
class GlassCard extends StatefulWidget {
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry? margin;
  final Clip? clipBehavior;
  final ShapeBorder? shape;
  const GlassCard({
    super.key,
    required this.child,
    this.color,
    this.margin,
    this.clipBehavior,
    this.shape,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!GlassScope.of(context)) {
      return Card(
        color: widget.color,
        margin: widget.margin,
        clipBehavior: widget.clipBehavior,
        shape: widget.shape,
        child: widget.child,
      );
    }
    var radius = 20.0;
    Color? border;
    var bw = 1.2;
    final s = widget.shape;
    if (s is RoundedRectangleBorder) {
      final br = s.borderRadius;
      if (br is BorderRadius) radius = br.topLeft.x;
      // tepi tebal = penanda khusus (mis. produk yang sudah di keranjang)
      if (s.side.width > 1) {
        border = s.side.color;
        bw = s.side.width;
      }
    }
    Widget w = GlassPanel(
      radius: radius,
      blur: 14,
      tint: GlassScope.darkOf(context)
          ? Colors.white
          : (widget.color ?? Colors.white),
      // saat ditekan kaca sedikit lebih terang, seperti terangkat
      strength: _pressed ? 1.25 : 1.0,
      borderColor: border,
      borderWidth: bw,
      child: Material(type: MaterialType.transparency, child: widget.child),
    );
    w = AnimatedScale(
      scale: _pressed ? 1.015 : 1.0,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      child: w,
    );
    // Listener tidak ikut berebut gestur, jadi tap/scroll di dalam kartu
    // tetap bekerja seperti biasa.
    w = Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: w,
    );
    final m = widget.margin;
    if (m != null) w = Padding(padding: m, child: w);
    return w;
  }
}

/// Posisi vertikal kursor (koordinat layar) untuk efek Dock: tombol yang
/// dekat dengan kursor membesar bertahap, yang jauh kembali normal.
class GlassDockScope extends InheritedNotifier<ValueNotifier<double?>> {
  const GlassDockScope({
    super.key,
    required ValueNotifier<double?> y,
    required Widget child,
  }) : super(notifier: y, child: child);
}

/// Tombol bulat untuk sidebar kaca berbentuk pil. Saat kursor melayang atau
/// jari menyentuh, muncul gelembung kaca yang membesar ("timbul") di
/// belakang ikon. Menu aktif berupa lingkaran putih dengan titik penanda di
/// sisi kiri.
class GlassBubbleButton extends StatefulWidget {
  final IconData? icon;
  final Widget? child;
  final String? tooltip;
  final bool selected;
  final VoidCallback onTap;
  final double size;
  final Color activeColor;

  /// Warna ikon saat tidak aktif (kosong = putih).
  final Color? iconColor;

  /// Warna lingkaran menu aktif dan titik penandanya.
  final Color selectedFill;

  /// Warna ikon di dalam lingkaran aktif (kosong = [activeColor]).
  final Color? selectedIconColor;

  /// false = lingkaran menu aktif digambar pihak luar (mis. meluncur antar
  /// menu); tombol hanya mengubah warna ikon dan titik penanda.
  final bool paintSelection;
  const GlassBubbleButton({
    super.key,
    this.icon,
    this.child,
    this.tooltip,
    this.selected = false,
    required this.onTap,
    this.size = 48,
    this.activeColor = const Color(0xFF97291F),
    this.iconColor,
    this.selectedFill = Colors.white,
    this.selectedIconColor,
    this.paintSelection = true,
  });

  @override
  State<GlassBubbleButton> createState() => _GlassBubbleButtonState();
}

class _GlassBubbleButtonState extends State<GlassBubbleButton> {
  bool _hover = false;
  bool _down = false;

  /// Skala ala Dock macOS: 1.0 jauh dari kursor, sampai 1.3 tepat di bawahnya.
  double _dockScale(double? pointerY) {
    if (pointerY == null) return _hover ? 1.08 : 1.0;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return 1.0;
    final cy = box.localToGlobal(Offset(0, box.size.height / 2)).dy;
    final d = cy - pointerY;
    return 1.0 + 0.30 * math.exp(-(d * d) / (2 * 55 * 55));
  }

  @override
  Widget build(BuildContext context) {
    final sz = widget.size;
    final active = _hover || _down;
    final dark = GlassScope.darkOf(context);
    final sel = widget.selected;
    final paintSel = sel && widget.paintSelection;
    final pointerY = context
        .dependOnInheritedWidgetOfExactType<GlassDockScope>()
        ?.notifier
        ?.value;

    final iconTarget = sel
        ? (widget.selectedIconColor ?? widget.activeColor)
        : (widget.iconColor ?? Colors.white.withValues(alpha: 0.92));
    final Widget content = widget.child ??
        TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: iconTarget),
          duration: const Duration(milliseconds: 300),
          builder: (_, c, __) => Icon(widget.icon, size: 22, color: c),
        );

    final face = SizedBox(
      width: sz,
      height: sz,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // lingkaran menu aktif: membesar halus dari kecil
          AnimatedScale(
            scale: paintSel ? 1 : 0.6,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              opacity: paintSel ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                width: sz,
                height: sz,
                decoration: BoxDecoration(
                  color: widget.selectedFill,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // saat disentuh/kursor di atasnya: cakram kaca tipis dengan
          // bayangan di bawahnya, jadi tombol tampak terangkat
          AnimatedOpacity(
            opacity: (active && !paintSel) ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: Container(
              width: sz,
              height: sz,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? [
                          Colors.white.withValues(alpha: 0.22),
                          Colors.white.withValues(alpha: 0.06),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.75),
                          const Color(0xFF97291F).withValues(alpha: 0.07),
                        ],
                ),
                border: Border.all(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.28)
                        : const Color(0xFF97291F).withValues(alpha: 0.16),
                    width: 1),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF97291F).withValues(alpha: 0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
            ),
          ),
          content,
        ],
      ),
    );

    Widget w = Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: AnimatedScale(
              scale: sel ? 1 : 0,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                    color: widget.selectedFill, shape: BoxShape.circle),
              ),
            ),
          ),
        ),
        AnimatedScale(
          scale: (_down ? 1.1 : 1.0) * _dockScale(pointerY),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          // terangkat sedikit ke atas saat disentuh
          child: AnimatedSlide(
            offset: Offset(0, active ? -0.07 : 0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: face,
          ),
        ),
      ],
    );

    w = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SizedBox(
            width: double.infinity,
            height: sz + 12,
            child: w,
          ),
        ),
      ),
    );
    final tip = widget.tooltip;
    if (tip != null && tip.isNotEmpty) {
      w = Tooltip(message: tip, preferBelow: false, child: w);
    }
    return w;
  }
}

/// Latar AppBar saat Tema Kaca aktif: kaca berwarna merah merek.
class GlassAppBarBackground extends StatelessWidget {
  const GlassAppBarBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xFF97291F).withValues(alpha: 0.88),
                const Color(0xFF97291F).withValues(alpha: 0.72),
              ],
            ),
            border: Border(
              bottom: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
            ),
          ),
        ),
      ),
    );
  }
}
