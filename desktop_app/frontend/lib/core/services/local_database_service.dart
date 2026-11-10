import 'dart:io';
import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mediwise_pc/core/config/app_config.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';

class LocalDatabase {
  LocalDatabase({String? databasePath}) : _path = databasePath;
  static final instance = LocalDatabase();
  final String? _path;
  Future<Database>? _opening;

  Future<Database> _open() async {
    final path = _path ?? AppConfig.databasePath;
    if (!await File(path).exists()) {
      throw StateError('Database not found at $path. Start the desktop backend once to initialize it.');
    }
    sqfliteFfiInit();
    return databaseFactoryFfi.openDatabase(path,
      options: OpenDatabaseOptions(readOnly: true));
  }

  Future<Database> get _database async {
    final opening = _opening ??= _open();
    try {
      return await opening;
    } catch (_) {
      if (identical(_opening, opening)) _opening = null;
      rethrow;
    }
  }

  Future<void> close() async {
    final opening = _opening;
    if (opening == null) return;
    _opening = null;
    await (await opening).close();
  }

  Future<String> _owner(Database db) async {
    final rows = await db.rawQuery('SELECT id FROM profiles LIMIT 1');
    if (rows.isEmpty) throw StateError('Desktop database has no owner. Start the backend to initialize it.');
    return rows.first['id'] as String;
  }

  Future<List<Medicine>> medicines() async {
    final db = await _database;
    final rows = await db.rawQuery('''
      SELECT m.*, COALESCE(s.base_unit, 'unit') AS base_unit,
        COALESCE(s.units_per_strip, 1) AS units_per_strip,
        COALESCE(s.strips_per_box, 1) AS strips_per_box,
        s.low_stock_threshold, s.reorder_target,
        COALESCE(s.near_expiry_days, 90) AS near_expiry_days
      FROM medicines m LEFT JOIN medicine_stock_settings s
        ON s.user_id = m.user_id AND s.medicine_name = trim(m.medicine_name) COLLATE NOCASE
      WHERE m.user_id = ?
      ORDER BY m.medicine_name COLLATE NOCASE,
        CASE WHEN m.expiry_date IS NULL OR m.expiry_date = '' THEN 1 ELSE 0 END,
        m.expiry_date, m.batch_no
    ''', [await _owner(db)]);
    return rows.map((row) => Medicine(Map<String, dynamic>.from(row))).toList();
  }

  Future<List<Map<String, dynamic>>> bills({required bool purchase, String customerName = '',
      String search = '', String? fromDate, String? toDate}) async {
    final db = await _database;
    final table = purchase ? 'purchases' : 'sales';
    final customer = customerName.trim();
    final filtered = !purchase && customer.isNotEmpty;
    final partyColumn = purchase ? 'supplier_name' : 'customer_name';
    final dateColumn = purchase ? 'purchase_date' : 'sale_date';
    final keyword = search.trim().toLowerCase();
    final rows = await db.rawQuery('''
      SELECT id, user_id, bill_no, $partyColumn, $dateColumn, total_amount, created_at
      FROM $table WHERE user_id = ?
      ${filtered ? 'AND lower(trim(customer_name)) = lower(?)' : ''}
      ${keyword.isNotEmpty ? "AND (instr(lower(COALESCE(bill_no, '')), ?) > 0 OR instr(lower(COALESCE($partyColumn, '')), ?) > 0)" : ''}
      ${fromDate != null ? 'AND $dateColumn >= ?' : ''}
      ${toDate != null ? 'AND $dateColumn <= ?' : ''}
      ORDER BY created_at DESC, rowid DESC
    ''', [await _owner(db), if (filtered) customer, if (keyword.isNotEmpty) ...[keyword, keyword],
      if (fromDate != null) fromDate, if (toDate != null) toDate]);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>> billDetails({required bool purchase, required String id}) async {
    final db = await _database;
    final table = purchase ? 'purchases' : 'sales';
    final itemTable = purchase ? 'purchase_items' : 'sale_items';
    final reference = purchase ? 'purchase_id' : 'sale_id';
    final headers = await db.rawQuery('SELECT * FROM $table WHERE id = ? AND user_id = ?',
      [id, await _owner(db)]);
    if (headers.isEmpty) throw StateError('Bill not found');
    final items = await db.rawQuery('SELECT * FROM $itemTable WHERE $reference = ? ORDER BY rowid', [id]);
    return {...headers.first, 'items': items.map((row) => Map<String, dynamic>.from(row)).toList()};
  }

  Future<List<String>> customers(String search) async {
    final query = search.trim().toLowerCase();
    if (query.isEmpty) return [];
    final db = await _database;
    final pattern = '${query.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rows = await db.rawQuery(r'''
      SELECT MAX(trim(customer_name)) AS name FROM sales
      WHERE user_id = ? AND trim(customer_name) != ''
        AND lower(trim(customer_name)) LIKE ? ESCAPE '\'
      GROUP BY lower(trim(customer_name))
      ORDER BY MAX(created_at) DESC LIMIT 20
    ''', [await _owner(db), pattern]);
    return rows.map((row) => row['name'] as String).toList();
  }

  Future<Map<String, dynamic>> pharmacySettings() async {
    final db = await _database;
    final rows = await db.rawQuery('SELECT settings_json FROM pharmacy_settings WHERE user_id = ?', [await _owner(db)]);
    return rows.isEmpty ? {} : Map<String, dynamic>.from(jsonDecode(rows.first['settings_json'] as String) as Map);
  }

  Future<List<Map<String, dynamic>>> suppliers(String search) async {
    final query = search.trim().toLowerCase();
    if (query.isEmpty) return [];
    final db = await _database;
    final rows = await db.rawQuery('''SELECT * FROM suppliers WHERE user_id = ?
      AND (instr(lower(name), ?) > 0 OR instr(phone, ?) > 0)
      ORDER BY name COLLATE NOCASE LIMIT 25''', [await _owner(db), query, query]);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>?> supplierMapping(String supplierId) async {
    final db = await _database;
    final rows = await db.rawQuery('''SELECT m.mapping_json FROM supplier_excel_mappings m
      JOIN suppliers s ON s.id = m.supplier_id WHERE m.supplier_id = ? AND s.user_id = ?''',
      [supplierId, await _owner(db)]);
    return rows.isEmpty ? null : Map<String, dynamic>.from(jsonDecode(rows.first['mapping_json'] as String) as Map);
  }

  Future<List<Map<String, dynamic>>> heldSales() async {
    final db = await _database;
    final rows = await db.rawQuery('SELECT * FROM sale_drafts WHERE user_id = ? ORDER BY updated_at DESC', [await _owner(db)]);
    return rows.map((row) => {...row, 'draft': jsonDecode(row['payload_json'] as String)}).toList();
  }

  Future<Map<String, dynamic>> heldSale(String id) async {
    final db = await _database;
    final rows = await db.rawQuery('SELECT * FROM sale_drafts WHERE id = ? AND user_id = ?', [id, await _owner(db)]);
    if (rows.isEmpty) throw StateError('Held bill no longer exists; refresh the list');
    return {...rows.first, 'draft': jsonDecode(rows.first['payload_json'] as String)};
  }

  Future<List<Map<String, dynamic>>> stockTransactions() async {
    final db = await _database;
    final rows = await db.rawQuery('''
      SELECT t.*, m.medicine_name FROM stock_transactions t
      LEFT JOIN medicines m ON m.id = t.medicine_id
      WHERE t.user_id = ? ORDER BY t.created_at DESC, t.rowid DESC
    ''', [await _owner(db)]);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }
}
