import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

/// Tahap 2 sinkronisasi: menyiapkan database lokal (SQLite) supaya perubahannya
/// terlacak otomatis, TANPA mengubah kode halaman mana pun.
///
/// Yang dilakukan (aman diulang, hanya sekali per tabel per aplikasi dibuka):
///  * tiap tabel diberi kolom `uuid` (id global) dan `dirty` (1 = belum terkirim),
///  * trigger SQLite menandai `dirty=1` saat baris ditambah/diubah,
///  * baris yang dihapus dicatat di `_tombstones` agar penghapusan ikut terkirim,
///  * perubahan stok dicatat sebagai selisih di `stock_moves_local` dan
///    `kemasan_moves_local` (bukan menimpa angka),
///  * tabel `_sync_flag`: saat layanan sinkronisasi (tahap 3) menulis data dari
///    server, flag = 1 sehingga tulisan itu tidak dianggap perubahan lokal.
///
/// File ini dibuat otomatis dan sudah diuji pada SQLite; jangan diubah manual.
class SyncSchema {
  static bool _auxReady = false;
  static final Set<String> _ready = {};

  static const _uuidTables = [
    'users',
    'outlet_groups',
    'outlets',
    'categories',
    'products',
    'variants',
    'transactions',
    'transaction_items',
    'attendance',
    'expenses',
    'sync_log',
    'held_orders',
  ];
  static const _allTables = [
    'users',
    'outlet_groups',
    'outlets',
    'categories',
    'products',
    'variants',
    'transactions',
    'transaction_items',
    'attendance',
    'expenses',
    'sync_log',
    'held_orders',
    'settings',
    'closing',
    'kemasan_stock',
    'account_outlets',
  ];

  static const _aux = [
    r'''CREATE TABLE IF NOT EXISTS _sync_flag(v INTEGER NOT NULL)''',
    r'''INSERT INTO _sync_flag(v) SELECT 0 WHERE NOT EXISTS (SELECT 1 FROM _sync_flag)''',
    r'''UPDATE _sync_flag SET v=0''',
    r'''CREATE TABLE IF NOT EXISTS _sync_meta(key TEXT PRIMARY KEY, value TEXT)''',
    r'''CREATE TABLE IF NOT EXISTS _tombstones(tbl TEXT NOT NULL, ukey TEXT NOT NULL, at TEXT, PRIMARY KEY(tbl, ukey))''',
    r'''CREATE TABLE IF NOT EXISTS stock_moves_local(uuid TEXT PRIMARY KEY, variant_uuid TEXT NOT NULL, delta INTEGER NOT NULL, reason TEXT, created_at TEXT, sent INTEGER NOT NULL DEFAULT 0)''',
    r'''CREATE TABLE IF NOT EXISTS kemasan_moves_local(uuid TEXT PRIMARY KEY, outlet TEXT NOT NULL, kemasan TEXT NOT NULL, delta INTEGER NOT NULL, reason TEXT, created_at TEXT, sent INTEGER NOT NULL DEFAULT 0)''',
    r'''CREATE TABLE IF NOT EXISTS held_orders(id INTEGER PRIMARY KEY AUTOINCREMENT, outlet TEXT, label TEXT, items TEXT, qty INTEGER DEFAULT 0, total INTEGER DEFAULT 0, user_name TEXT, created_at TEXT)''',
  ];

  static const _stmts = <String, List<String>>{
    'users': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE users SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_users_uuid ON users(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_users_ai''',
      r'''DROP TRIGGER IF EXISTS sy_users_au''',
      r'''DROP TRIGGER IF EXISTS sy_users_ad''',
      r'''DROP TRIGGER IF EXISTS sy_users_stock''',
      r'''CREATE TRIGGER sy_users_ai AFTER INSERT ON users WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE users SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_users_au AFTER UPDATE ON users WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE users SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_users_ad AFTER DELETE ON users WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('users',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'outlet_groups': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE outlet_groups SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_outlet_groups_uuid ON outlet_groups(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_outlet_groups_ai''',
      r'''DROP TRIGGER IF EXISTS sy_outlet_groups_au''',
      r'''DROP TRIGGER IF EXISTS sy_outlet_groups_ad''',
      r'''DROP TRIGGER IF EXISTS sy_outlet_groups_stock''',
      r'''CREATE TRIGGER sy_outlet_groups_ai AFTER INSERT ON outlet_groups WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE outlet_groups SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_outlet_groups_au AFTER UPDATE ON outlet_groups WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE outlet_groups SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_outlet_groups_ad AFTER DELETE ON outlet_groups WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('outlet_groups',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'outlets': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE outlets SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_outlets_uuid ON outlets(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_outlets_ai''',
      r'''DROP TRIGGER IF EXISTS sy_outlets_au''',
      r'''DROP TRIGGER IF EXISTS sy_outlets_ad''',
      r'''DROP TRIGGER IF EXISTS sy_outlets_stock''',
      r'''CREATE TRIGGER sy_outlets_ai AFTER INSERT ON outlets WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE outlets SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_outlets_au AFTER UPDATE ON outlets WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE outlets SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_outlets_ad AFTER DELETE ON outlets WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('outlets',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'categories': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE categories SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_categories_uuid ON categories(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_categories_ai''',
      r'''DROP TRIGGER IF EXISTS sy_categories_au''',
      r'''DROP TRIGGER IF EXISTS sy_categories_ad''',
      r'''DROP TRIGGER IF EXISTS sy_categories_stock''',
      r'''CREATE TRIGGER sy_categories_ai AFTER INSERT ON categories WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE categories SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_categories_au AFTER UPDATE ON categories WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE categories SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_categories_ad AFTER DELETE ON categories WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('categories',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'products': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE products SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_products_uuid ON products(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_products_ai''',
      r'''DROP TRIGGER IF EXISTS sy_products_au''',
      r'''DROP TRIGGER IF EXISTS sy_products_ad''',
      r'''DROP TRIGGER IF EXISTS sy_products_stock''',
      r'''CREATE TRIGGER sy_products_ai AFTER INSERT ON products WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE products SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_products_au AFTER UPDATE ON products WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE products SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_products_ad AFTER DELETE ON products WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('products',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'variants': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE variants SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_variants_uuid ON variants(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_variants_ai''',
      r'''DROP TRIGGER IF EXISTS sy_variants_au''',
      r'''DROP TRIGGER IF EXISTS sy_variants_ad''',
      r'''DROP TRIGGER IF EXISTS sy_variants_stock''',
      r'''CREATE TRIGGER sy_variants_ai AFTER INSERT ON variants WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE variants SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; INSERT INTO stock_moves_local(uuid,variant_uuid,delta,reason,created_at) SELECT lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))), uuid, NEW.stock, 'awal', datetime('now') FROM variants WHERE rowid=NEW.rowid AND COALESCE(NEW.stock,0)<>0; END''',
      r'''CREATE TRIGGER sy_variants_au AFTER UPDATE ON variants WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE variants SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_variants_ad AFTER DELETE ON variants WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('variants',OLD.uuid,datetime('now')); END''',
      r'''CREATE TRIGGER sy_variants_stock AFTER UPDATE OF stock ON variants WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND COALESCE(NEW.stock,0)<>COALESCE(OLD.stock,0) BEGIN INSERT INTO stock_moves_local(uuid,variant_uuid,delta,reason,created_at) VALUES(lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))), NEW.uuid, COALESCE(NEW.stock,0)-COALESCE(OLD.stock,0), 'ubah', datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'transactions': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE transactions SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_transactions_uuid ON transactions(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_transactions_ai''',
      r'''DROP TRIGGER IF EXISTS sy_transactions_au''',
      r'''DROP TRIGGER IF EXISTS sy_transactions_ad''',
      r'''DROP TRIGGER IF EXISTS sy_transactions_stock''',
      r'''CREATE TRIGGER sy_transactions_ai AFTER INSERT ON transactions WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE transactions SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_transactions_au AFTER UPDATE ON transactions WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE transactions SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_transactions_ad AFTER DELETE ON transactions WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('transactions',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'transaction_items': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE transaction_items SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_transaction_items_uuid ON transaction_items(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_transaction_items_ai''',
      r'''DROP TRIGGER IF EXISTS sy_transaction_items_au''',
      r'''DROP TRIGGER IF EXISTS sy_transaction_items_ad''',
      r'''DROP TRIGGER IF EXISTS sy_transaction_items_stock''',
      r'''CREATE TRIGGER sy_transaction_items_ai AFTER INSERT ON transaction_items WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE transaction_items SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_transaction_items_au AFTER UPDATE ON transaction_items WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE transaction_items SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_transaction_items_ad AFTER DELETE ON transaction_items WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('transaction_items',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'attendance': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE attendance SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_attendance_uuid ON attendance(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_attendance_ai''',
      r'''DROP TRIGGER IF EXISTS sy_attendance_au''',
      r'''DROP TRIGGER IF EXISTS sy_attendance_ad''',
      r'''DROP TRIGGER IF EXISTS sy_attendance_stock''',
      r'''CREATE TRIGGER sy_attendance_ai AFTER INSERT ON attendance WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE attendance SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_attendance_au AFTER UPDATE ON attendance WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE attendance SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_attendance_ad AFTER DELETE ON attendance WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('attendance',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'expenses': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE expenses SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_expenses_uuid ON expenses(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_expenses_ai''',
      r'''DROP TRIGGER IF EXISTS sy_expenses_au''',
      r'''DROP TRIGGER IF EXISTS sy_expenses_ad''',
      r'''DROP TRIGGER IF EXISTS sy_expenses_stock''',
      r'''CREATE TRIGGER sy_expenses_ai AFTER INSERT ON expenses WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE expenses SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_expenses_au AFTER UPDATE ON expenses WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE expenses SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_expenses_ad AFTER DELETE ON expenses WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('expenses',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'sync_log': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE sync_log SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_sync_log_uuid ON sync_log(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_sync_log_ai''',
      r'''DROP TRIGGER IF EXISTS sy_sync_log_au''',
      r'''DROP TRIGGER IF EXISTS sy_sync_log_ad''',
      r'''DROP TRIGGER IF EXISTS sy_sync_log_stock''',
      r'''CREATE TRIGGER sy_sync_log_ai AFTER INSERT ON sync_log WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE sync_log SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_sync_log_au AFTER UPDATE ON sync_log WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE sync_log SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_sync_log_ad AFTER DELETE ON sync_log WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('sync_log',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'held_orders': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''UPDATE held_orders SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE uuid IS NULL''',
      r'''CREATE UNIQUE INDEX IF NOT EXISTS ix_held_orders_uuid ON held_orders(uuid)''',
      r'''DROP TRIGGER IF EXISTS sy_held_orders_ai''',
      r'''DROP TRIGGER IF EXISTS sy_held_orders_au''',
      r'''DROP TRIGGER IF EXISTS sy_held_orders_ad''',
      r'''DROP TRIGGER IF EXISTS sy_held_orders_stock''',
      r'''CREATE TRIGGER sy_held_orders_ai AFTER INSERT ON held_orders WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN UPDATE held_orders SET uuid=lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))) WHERE rowid=NEW.rowid AND uuid IS NULL; END''',
      r'''CREATE TRIGGER sy_held_orders_au AFTER UPDATE ON held_orders WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE held_orders SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_held_orders_ad AFTER DELETE ON held_orders WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.uuid IS NOT NULL BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('held_orders',OLD.uuid,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'settings': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''DROP TRIGGER IF EXISTS sy_settings_ai''',
      r'''DROP TRIGGER IF EXISTS sy_settings_au''',
      r'''DROP TRIGGER IF EXISTS sy_settings_ad''',
      r'''DROP TRIGGER IF EXISTS sy_settings_stock''',
      r'''CREATE TRIGGER sy_settings_ai AFTER INSERT ON settings WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN DELETE FROM _tombstones WHERE tbl='settings' AND ukey=NEW.key; END''',
      r'''CREATE TRIGGER sy_settings_au AFTER UPDATE ON settings WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE settings SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_settings_ad AFTER DELETE ON settings WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('settings',OLD.key,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'closing': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''DROP TRIGGER IF EXISTS sy_closing_ai''',
      r'''DROP TRIGGER IF EXISTS sy_closing_au''',
      r'''DROP TRIGGER IF EXISTS sy_closing_ad''',
      r'''DROP TRIGGER IF EXISTS sy_closing_stock''',
      r'''CREATE TRIGGER sy_closing_ai AFTER INSERT ON closing WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN DELETE FROM _tombstones WHERE tbl='closing' AND ukey=NEW.outlet||'|'||NEW.day; END''',
      r'''CREATE TRIGGER sy_closing_au AFTER UPDATE ON closing WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE closing SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_closing_ad AFTER DELETE ON closing WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('closing',OLD.outlet||'|'||OLD.day,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'kemasan_stock': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''DROP TRIGGER IF EXISTS sy_kemasan_stock_ai''',
      r'''DROP TRIGGER IF EXISTS sy_kemasan_stock_au''',
      r'''DROP TRIGGER IF EXISTS sy_kemasan_stock_ad''',
      r'''DROP TRIGGER IF EXISTS sy_kemasan_stock_stock''',
      r'''CREATE TRIGGER sy_kemasan_stock_ai AFTER INSERT ON kemasan_stock WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN DELETE FROM _tombstones WHERE tbl='kemasan_stock' AND ukey=NEW.outlet||'|'||NEW.kemasan; INSERT INTO kemasan_moves_local(uuid,outlet,kemasan,delta,reason,created_at) SELECT lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))), NEW.outlet, NEW.kemasan, NEW.qty, 'awal', datetime('now') WHERE COALESCE(NEW.qty,0)<>0; END''',
      r'''CREATE TRIGGER sy_kemasan_stock_au AFTER UPDATE ON kemasan_stock WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE kemasan_stock SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_kemasan_stock_ad AFTER DELETE ON kemasan_stock WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('kemasan_stock',OLD.outlet||'|'||OLD.kemasan,datetime('now')); END''',
      r'''CREATE TRIGGER sy_kemasan_stock_stock AFTER UPDATE OF qty ON kemasan_stock WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND COALESCE(NEW.qty,0)<>COALESCE(OLD.qty,0) BEGIN INSERT INTO kemasan_moves_local(uuid,outlet,kemasan,delta,reason,created_at) VALUES(lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))), NEW.outlet, NEW.kemasan, COALESCE(NEW.qty,0)-COALESCE(OLD.qty,0), 'ubah', datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
    'account_outlets': [
      r'''UPDATE _sync_flag SET v=1''',
      r'''DROP TRIGGER IF EXISTS sy_account_outlets_ai''',
      r'''DROP TRIGGER IF EXISTS sy_account_outlets_au''',
      r'''DROP TRIGGER IF EXISTS sy_account_outlets_ad''',
      r'''DROP TRIGGER IF EXISTS sy_account_outlets_stock''',
      r'''CREATE TRIGGER sy_account_outlets_ai AFTER INSERT ON account_outlets WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN DELETE FROM _tombstones WHERE tbl='account_outlets' AND ukey=COALESCE((SELECT uuid FROM users WHERE id=NEW.user_id),CAST(NEW.user_id AS TEXT))||'|'||NEW.outlet; END''',
      r'''CREATE TRIGGER sy_account_outlets_au AFTER UPDATE ON account_outlets WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 AND OLD.dirty=0 AND NEW.dirty=0 BEGIN UPDATE account_outlets SET dirty=1 WHERE rowid=NEW.rowid; END''',
      r'''CREATE TRIGGER sy_account_outlets_ad AFTER DELETE ON account_outlets WHEN (SELECT v FROM _sync_flag LIMIT 1)=0 BEGIN INSERT OR REPLACE INTO _tombstones(tbl,ukey,at) VALUES('account_outlets',COALESCE((SELECT uuid FROM users WHERE id=OLD.user_id),CAST(OLD.user_id AS TEXT))||'|'||OLD.outlet,datetime('now')); END''',
      r'''UPDATE _sync_flag SET v=0''',
    ],
  };

  static const _seed = <String, List<String>>{
    'variants': [
      r'''INSERT INTO stock_moves_local(uuid,variant_uuid,delta,reason,created_at) SELECT lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))), uuid, stock, 'awal', datetime('now') FROM variants WHERE COALESCE(stock,0)<>0 AND uuid IS NOT NULL''',
    ],
    'kemasan_stock': [
      r'''INSERT INTO kemasan_moves_local(uuid,outlet,kemasan,delta,reason,created_at) SELECT lower(hex(randomblob(4)))||'-'||lower(hex(randomblob(2)))||'-4'||substr(lower(hex(randomblob(2))),2)||'-'||substr('89ab',abs(random())%4+1,1)||substr(lower(hex(randomblob(2))),2)||'-'||lower(hex(randomblob(6))), outlet, kemasan, qty, 'awal', datetime('now') FROM kemasan_stock WHERE COALESCE(qty,0)<>0''',
    ],
  };

  /// Panggil setiap database dibuka dan setiap `_v3` selesai. Murah: setelah
  /// semua tabel siap, hanya memeriksa daftar yang sudah beres.
  static Future<void> apply(Database d) async {
    if (_ready.length == _allTables.length) return;
    try {
      if (!_auxReady) {
        for (final s in _aux) {
          await d.execute(s);
        }
        _auxReady = true;
      }
      final have = (await d.rawQuery(
              "SELECT name FROM sqlite_master WHERE type='table'"))
          .map((r) => r['name'] as String)
          .toSet();
      for (final t in _allTables) {
        if (_ready.contains(t) || !have.contains(t)) continue;
        final cols = (await d.rawQuery('PRAGMA table_info($t)'))
            .map((c) => c['name'] as String)
            .toSet();
        final b = d.batch();
        b.execute('UPDATE _sync_flag SET v=1');
        var addedDirty = false;
        if (_uuidTables.contains(t) && !cols.contains('uuid')) {
          b.execute('ALTER TABLE $t ADD COLUMN uuid TEXT');
        }
        if (!cols.contains('dirty')) {
          b.execute('ALTER TABLE $t ADD COLUMN dirty INTEGER NOT NULL DEFAULT 1');
          addedDirty = true;
        }
        for (final s in _stmts[t]!) {
          b.execute(s);
        }
        if (addedDirty) {
          // tabel lama yang baru dilacak: stok yang sudah ada dikirim sebagai
          // selisih awal
          for (final s in _seed[t] ?? const <String>[]) {
            b.execute(s);
          }
        }
        b.execute('UPDATE _sync_flag SET v=0');
        await b.commit(noResult: true);
        _ready.add(t);
      }
    } catch (e) {
      // jangan sampai kasir gagal dibuka; dicoba lagi pada pemanggilan berikut
      debugPrint('SyncSchema.apply gagal: $e');
      try {
        await d.execute('UPDATE _sync_flag SET v=0');
      } catch (_) {}
    }
  }
}