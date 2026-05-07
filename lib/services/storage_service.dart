import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

class StorageService {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = join(dir.path, 'odoo_handheld.db');
    return openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE pending_orders (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            customer_id INTEGER NOT NULL,
            order_lines TEXT NOT NULL,
            total REAL NOT NULL,
            date TEXT NOT NULL,
            status TEXT NOT NULL,
            zone_id INTEGER,
            app_user_name TEXT,
            note TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE cached_products (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            price REAL NOT NULL,
            stock REAL NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE zones (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            salesperson_id INTEGER NOT NULL,
            customer_ids TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE cached_customers (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,
            zone_id INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE app_users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            profile_name TEXT NOT NULL,
            base_url TEXT NOT NULL,
            db_name TEXT NOT NULL,
            username TEXT NOT NULL,
            api_key TEXT NOT NULL,
            is_default INTEGER NOT NULL DEFAULT 0
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS app_users (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              profile_name TEXT NOT NULL,
              base_url TEXT NOT NULL,
              db_name TEXT NOT NULL,
              username TEXT NOT NULL,
              api_key TEXT NOT NULL,
              is_default INTEGER NOT NULL DEFAULT 0
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE pending_orders ADD COLUMN app_user_name TEXT');
          await db.execute('ALTER TABLE pending_orders ADD COLUMN note TEXT');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE cached_products ADD COLUMN stock REAL NOT NULL DEFAULT 0');
        }
      },
    );
  }

  Future<int> savePendingOrder(Map<String, dynamic> order) async {
    final db = await this.db;
    return db.insert('pending_orders', order);
  }

  Future<List<Map<String, dynamic>>> getPendingOrders() async {
    final db = await this.db;
    return db.query('pending_orders', where: 'status = ?', whereArgs: ['pending']);
  }

  Future<void> updateOrderStatus(int id, String status) async {
    final db = await this.db;
    await db.update('pending_orders', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> saveZones(List<Map<String, dynamic>> zones) async {
    final db = await this.db;
    await db.delete('zones');
    for (final zone in zones) {
      await db.insert('zones', {
        'id': zone['id'],
        'name': zone['name'],
        'salesperson_id': zone['salesperson_id'] is List ? zone['salesperson_id'][0] : zone['salesperson_id'],
        'customer_ids': jsonEncode(zone['customer_ids'] ?? []),
      });
    }
  }

  Future<List<Map<String, dynamic>>> getZones() async {
    final db = await this.db;
    final zones = await db.query('zones');
    return zones.map((zone) => {
      ...zone,
      'customer_ids': jsonDecode(zone['customer_ids'] as String),
    }).toList();
  }

  Future<void> saveProducts(List<Map<String, dynamic>> products) async {
    final db = await this.db;
    await db.delete('cached_products');
    for (final product in products) {
      await db.insert('cached_products', {
        'id': product['id'],
        'name': product['name'],
        'price': product['list_price'],
        'stock': product['qty_available'] ?? 0,
      });
    }
  }

  Future<List<Map<String, dynamic>>> getProducts() async {
    final db = await this.db;
    return db.query('cached_products');
  }

  Future<void> saveCustomers(List<Map<String, dynamic>> customers, int zoneId) async {
    final db = await this.db;
    await db.delete('cached_customers', where: 'zone_id = ?', whereArgs: [zoneId]);
    for (final customer in customers) {
      await db.insert('cached_customers', {
        'id': customer['id'],
        'name': customer['name'],
        'zone_id': zoneId,
      });
    }
  }

  Future<List<Map<String, dynamic>>> getCustomersByZone(int zoneId) async {
    final db = await this.db;
    return db.query('cached_customers', where: 'zone_id = ?', whereArgs: [zoneId]);
  }

  Future<List<Map<String, dynamic>>> getAppUsers() async {
    final db = await this.db;
    return db.query('app_users', orderBy: 'is_default DESC, profile_name ASC');
  }

  Future<Map<String, dynamic>?> getDefaultAppUser() async {
    final db = await this.db;
    final users = await db.query('app_users', where: 'is_default = ?', whereArgs: [1], limit: 1);
    if (users.isEmpty) {
      return null;
    }
    return users.first;
  }

  Future<int> saveAppUser(Map<String, dynamic> user) async {
    final db = await this.db;
    await db.update('app_users', {'is_default': 0});
    return db.insert('app_users', {
      'profile_name': user['profile_name'],
      'base_url': user['base_url'] ?? '',
      'db_name': user['db_name'] ?? '',
      'username': user['username'] ?? '',
      'api_key': user['api_key'] ?? '',
      'is_default': 1,
    });
  }

  Future<void> setDefaultAppUser(int id) async {
    final db = await this.db;
    await db.transaction((txn) async {
      await txn.update('app_users', {'is_default': 0});
      await txn.update('app_users', {'is_default': 1}, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> deleteAppUser(int id) async {
    final db = await this.db;
    await db.delete('app_users', where: 'id = ?', whereArgs: [id]);
  }
}
