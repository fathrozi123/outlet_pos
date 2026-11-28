import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'cloud_storage.dart' show appMessenger;
import 'db.dart';
import 'db_factory.dart' if (dart.library.js_interop) 'db_factory_web.dart';
import 'glass.dart';
import 'login.dart';
import 'prefs.dart';
import 'sync_service.dart';

const kRed = Color(0xFF97291F);

ThemeData buildTheme({bool glass = false, bool dark = false}) {
  // latar kaca gelap: skema warna gelap, panel kaca bening, teks terang
  final dk = glass && dark;
  final line = dk ? const Color(0x40FFFFFF) : const Color(0xFFF0CFCF);
  final accent = dk ? const Color(0xFFFF9C91) : kRed;
  final lightScheme =
      ColorScheme.fromSeed(seedColor: kRed, brightness: Brightness.light)
          .copyWith(
    primary: kRed,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFF6E1DF),
    onPrimaryContainer: const Color(0xFF6B1C14),
    secondary: const Color(0xFF97291F),
    onSecondary: Colors.white,
    secondaryContainer: const Color(0xFFF6E1DF),
    onSecondaryContainer: const Color(0xFF6B1C14),
    surface: Colors.white,
    onSurface: const Color(0xFF2B1B1B),
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFFFF6F6),
    surfaceContainer: const Color(0xFFFFF0F0),
    surfaceContainerHigh: Colors.white,
    surfaceContainerHighest: const Color(0xFFFCE8E8),
    outline: const Color(0xFF8D6E6E),
    outlineVariant: const Color(0xFFF0CFCF),
  );
  final scheme = !dk
      ? lightScheme
      : ColorScheme.fromSeed(seedColor: kRed, brightness: Brightness.dark)
          .copyWith(
          primary: const Color(0xFFE5574B),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFF5A1D17),
          onPrimaryContainer: const Color(0xFFFFDAD5),
          secondary: const Color(0xFFC8392E),
          onSecondary: Colors.white,
          secondaryContainer: const Color(0xFF5A1D17),
          onSecondaryContainer: const Color(0xFFFFDAD5),
          surface: const Color(0xFF181C26),
          onSurface: const Color(0xFFF2F3F7),
          onSurfaceVariant: const Color(0xFFC9CDD8),
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: const Color(0xFF10131A),
          surfaceContainerLow: const Color(0xFF141821),
          surfaceContainer: const Color(0xFF1A1F2A),
          surfaceContainerHigh: const Color(0xFF212733),
          surfaceContainerHighest: const Color(0xFF2A3140),
          outline: const Color(0xFFB5B9C6),
          outlineVariant: const Color(0x33FFFFFF),
        );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
        glass ? Colors.transparent : const Color(0xFFFBF8F8),
    appBarTheme: AppBarTheme(
      backgroundColor: glass ? Colors.transparent : kRed,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kRed,
      foregroundColor: Colors.white,
      elevation: 3,
    ),
    cardTheme: CardThemeData(
      color: dk
          ? const Color(0x1FFFFFFF)
          : glass
              ? const Color(0x59FFFFFF)
              : Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(glass ? 20 : 16),
        side: BorderSide(
            color: dk
                ? const Color(0x33FFFFFF)
                : glass
                    ? const Color(0xB3FFFFFF)
                    : const Color(0xFFF3E6E6),
            width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dk
          ? const Color(0xE61C2130)
          : glass
              ? const Color(0xD1FFFFFF)
              : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: glass ? 0 : 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: glass
            ? BorderSide(
                color: dk ? const Color(0x33FFFFFF) : const Color(0xCCFFFFFF),
                width: 1.2)
            : BorderSide.none,
      ),
      titleTextStyle: TextStyle(
        color: dk ? Colors.white : const Color(0xFF2B1B1B),
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dk
          ? const Color(0xE61C2130)
          : glass
              ? const Color(0xD9FFFFFF)
              : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: glass ? 0 : 8,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: glass
            ? BorderSide(
                color: dk ? const Color(0x33FFFFFF) : const Color(0xCCFFFFFF),
                width: 1.2)
            : BorderSide.none,
      ),
      showDragHandle: true,
      dragHandleColor: dk ? const Color(0x66FFFFFF) : const Color(0xFFE0C4C4),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dk
          ? const Color(0x1AFFFFFF)
          : glass
              ? const Color(0x73FFFFFF)
              : const Color(0xFFFFF9F9),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accent, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF97291F), width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF97291F), width: 1.8),
      ),
      hintStyle: TextStyle(
          color: dk ? const Color(0xFFA9AEBD) : const Color(0xFFB09898),
          fontSize: 14),
      labelStyle: TextStyle(
          color: dk ? const Color(0xFFC5C9D6) : const Color(0xFF8D6E6E)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kRed,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: line),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: line, width: 1),
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(
      color: dk ? const Color(0x26FFFFFF) : const Color(0xFFF5E6E6),
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: const Color(0xFF2B1B1B),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
    ),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initDbFactory(); // web: SQLite WASM; Android: tidak berbuat apa-apa
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ));
    await Db.db; // buat database + data awal
    await Prefs.load();
    await Cloud.init(); // koneksi Supabase (aman walau offline)
    SyncService.start(); // sinkronisasi otomatis saat ada internet
  } catch (e, st) {
    // jangan biarkan layar kosong: tampilkan penyebabnya
    runApp(MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: SelectableText('Gagal memulai aplikasi:\n\n$e\n\n$st'),
            ),
          ),
        ),
      ),
    ));
    return;
  }
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Prefs.kaca, Prefs.kacaLatar]),
        builder: (_, __) {
          final glass = Prefs.kaca.value;
          final latar = Prefs.kacaLatar.value;
          final dark = latar == 'gelap';
          return MaterialApp(
            title: 'Kasir Outlet',
            scaffoldMessengerKey: appMessenger,
            debugShowCheckedModeBanner: false,
            theme: buildTheme(glass: glass, dark: dark),
            builder: (context, child) => GlassBackground(
                glass: glass,
                latar: latar,
                child: child ?? const SizedBox.shrink()),
            home: const LoginPage(),
          );
        },
      );
}
