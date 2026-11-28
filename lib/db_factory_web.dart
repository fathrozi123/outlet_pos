import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Web: SQLite berjalan di browser (WASM) dan tersimpan di IndexedDB,
/// jadi kode database aplikasi yang sama dipakai tanpa perubahan.
Future<void> initDbFactory() async {
  databaseFactory = databaseFactoryFfiWebNoWebWorker;
}
