import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/customer.dart';
import '../models/fruit_batch.dart';
import '../models/fruit_catalog_item.dart';
import '../models/labor_payment.dart';
import '../models/non_stock_bill_record.dart';
import '../models/sale.dart';
import '../models/sale_return.dart';
import '../models/vendor.dart';
import '../models/vendor_settlement.dart';

class VendorUnsettledSummary {
  final Vendor vendor;
  final double unsettledGrossSales;
  final double unsettledCommission;
  final double unsettledPayable;
  final double remainingStockKg;
  final int remainingStockBoxes;
  final int unsettledItemCount;

  const VendorUnsettledSummary({
    required this.vendor,
    required this.unsettledGrossSales,
    required this.unsettledCommission,
    required this.unsettledPayable,
    required this.remainingStockKg,
    this.remainingStockBoxes = 0,
    required this.unsettledItemCount,
  });
}

class DailyReportSummary {
  final DateTime date;
  final double totalSales;
  final double cashSales;
  final double bankSales;
  final double partialCashCollected;
  final double creditGiven;
  final double creditPaymentsCollected;
  final double totalCommission;
  final double totalReturns;
  final double cashRefunds;
  final double laborPaymentsTotal;
  final int invoiceCount;

  const DailyReportSummary({
    required this.date,
    required this.totalSales,
    required this.cashSales,
    this.bankSales = 0.0,
    required this.partialCashCollected,
    required this.creditGiven,
    required this.creditPaymentsCollected,
    required this.totalCommission,
    this.totalReturns = 0.0,
    this.cashRefunds = 0.0,
    this.laborPaymentsTotal = 0.0,
    required this.invoiceCount,
  });

  double get totalCashInHand =>
      cashSales +
      partialCashCollected +
      creditPaymentsCollected -
      cashRefunds -
      laborPaymentsTotal;
}

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const int _dbVersion = 9;
  static const String _dbName = 'fruit_wholesale_pos.db';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE vendors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        area TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE fruit_batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        batch_code TEXT NOT NULL UNIQUE,
        vendor_id INTEGER NOT NULL,
        fruit_name TEXT NOT NULL,
        quality TEXT NOT NULL DEFAULT '',
        stock_unit TEXT NOT NULL DEFAULT 'kg',
        stock_source TEXT NOT NULL DEFAULT 'vendor',
        purchase_unit_cost REAL NOT NULL DEFAULT 0,
        purchase_total_cost REAL NOT NULL DEFAULT 0,
        supplier_name TEXT NOT NULL DEFAULT '',
        initial_weight_kg REAL NOT NULL,
        remaining_weight_kg REAL NOT NULL,
        initial_crates INTEGER NOT NULL DEFAULT 0,
        remaining_crates INTEGER NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        is_closed INTEGER NOT NULL DEFAULT 0,
        damaged_weight_kg REAL NOT NULL DEFAULT 0,
        damaged_crates INTEGER NOT NULL DEFAULT 0,
        damage_notes TEXT NOT NULL DEFAULT '',
        damage_settlement_id INTEGER,
        received_at TEXT NOT NULL,
        FOREIGN KEY (vendor_id) REFERENCES vendors(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        shop_name TEXT NOT NULL DEFAULT '',
        credit_limit REAL NOT NULL DEFAULT 0,
        outstanding_balance REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_no TEXT NOT NULL UNIQUE,
        customer_id INTEGER,
        customer_name TEXT NOT NULL,
        payment_mode TEXT NOT NULL,
        is_cheque INTEGER NOT NULL DEFAULT 0,
        cheque_no TEXT NOT NULL DEFAULT '',
        include_previous_balance INTEGER NOT NULL DEFAULT 0,
        previous_customer_balance REAL NOT NULL DEFAULT 0,
        labor_charge REAL NOT NULL DEFAULT 0,
        transport_charge REAL NOT NULL DEFAULT 0,
        discount REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL,
        paid_amount REAL NOT NULL,
        balance_amount REAL NOT NULL,
        settled_credit_amount REAL NOT NULL DEFAULT 0,
        commission_total REAL NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE vendor_settlements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        settlement_no TEXT NOT NULL UNIQUE,
        vendor_id INTEGER NOT NULL,
        batch_id INTEGER,
        gross_sales REAL NOT NULL,
        commission_amount REAL NOT NULL,
        labor_charge REAL NOT NULL DEFAULT 0,
        transport_charge REAL NOT NULL DEFAULT 0,
        net_payable REAL NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'cash',
        notes TEXT NOT NULL DEFAULT '',
        settled_at TEXT NOT NULL,
        FOREIGN KEY (vendor_id) REFERENCES vendors(id) ON DELETE RESTRICT,
        FOREIGN KEY (batch_id) REFERENCES fruit_batches(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        batch_id INTEGER NOT NULL,
        batch_code TEXT NOT NULL,
        vendor_id INTEGER NOT NULL,
        fruit_name TEXT NOT NULL,
        weight_kg REAL NOT NULL,
        crates INTEGER NOT NULL DEFAULT 0,
        priced_by_box INTEGER NOT NULL DEFAULT 0,
        unit_price REAL NOT NULL,
        line_total REAL NOT NULL,
        commission_amount REAL NOT NULL,
        vendor_amount REAL NOT NULL,
        settlement_id INTEGER,
        FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE CASCADE,
        FOREIGN KEY (batch_id) REFERENCES fruit_batches(id) ON DELETE RESTRICT,
        FOREIGN KEY (vendor_id) REFERENCES vendors(id) ON DELETE RESTRICT,
        FOREIGN KEY (settlement_id) REFERENCES vendor_settlements(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE credit_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        receipt_no TEXT NOT NULL UNIQUE,
        customer_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        previous_balance REAL NOT NULL,
        remaining_balance REAL NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        paid_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
      )
    ''');

    await _createV2Tables(db);
    await _createV5Tables(db);
    await _createV7Tables(db);
    await _createV9Tables(db);

    await db.execute(
        'CREATE INDEX idx_batches_vendor ON fruit_batches(vendor_id)');
    await db.execute(
        'CREATE INDEX idx_sales_created_at ON sales(created_at)');
    await db.execute(
        'CREATE INDEX idx_sale_items_vendor ON sale_items(vendor_id, settlement_id)');
    await db.execute(
        'CREATE INDEX idx_credit_payments_customer ON credit_payments(customer_id)');
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final exists = cols.any((c) => c['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createV2Tables(db);
    }
    if (oldVersion < 3) {
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'stock_unit',
        "TEXT NOT NULL DEFAULT 'kg'",
      );
    }
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        'sales',
        'labor_charge',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'transport_charge',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sale_items',
        'priced_by_box',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'fruit_catalog',
        'name_si',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        'fruit_catalog',
        'name_en',
        "TEXT NOT NULL DEFAULT ''",
      );
      // Populate name_si and name_en from existing combined names
      final rows = await db.query('fruit_catalog');
      for (final r in rows) {
        final parsed = FruitCatalogItem.fromMap(r);
        await db.update(
          'fruit_catalog',
          {'name_si': parsed.nameSi, 'name_en': parsed.nameEn},
          where: 'id = ?',
          whereArgs: [parsed.id],
        );
      }
    }
    if (oldVersion < 5) {
      await _createV5Tables(db);
    }
    if (oldVersion < 6) {
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'stock_source',
        "TEXT NOT NULL DEFAULT 'vendor'",
      );
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'purchase_unit_cost',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'purchase_total_cost',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'supplier_name',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'discount',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'settled_credit_amount',
        'REAL NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 7) {
      await _addColumnIfMissing(
        db,
        'sales',
        'is_cheque',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'cheque_no',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'include_previous_balance',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'sales',
        'previous_customer_balance',
        'REAL NOT NULL DEFAULT 0',
      );
      await _createV7Tables(db);
    }
    if (oldVersion < 8) {
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'damaged_weight_kg',
        'REAL NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'damaged_crates',
        'INTEGER NOT NULL DEFAULT 0',
      );
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'damage_notes',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'damage_settlement_id',
        'INTEGER',
      );
    }
    if (oldVersion < 9) {
      await _addColumnIfMissing(
        db,
        'fruit_batches',
        'quality',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        'labor_payments',
        'payment_method',
        "TEXT NOT NULL DEFAULT 'cash'",
      );
      await _addColumnIfMissing(
        db,
        'labor_payments',
        'category',
        "TEXT NOT NULL DEFAULT 'other'",
      );
      await _addColumnIfMissing(
        db,
        'labor_payments',
        'vendor_id',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        'labor_payments',
        'vendor_name',
        "TEXT NOT NULL DEFAULT ''",
      );
      await _addColumnIfMissing(
        db,
        'labor_payments',
        'settlement_id',
        'INTEGER',
      );
      await _addColumnIfMissing(
        db,
        'vendor_settlements',
        'payment_method',
        "TEXT NOT NULL DEFAULT 'cash'",
      );
      await _createV9Tables(db);
    }
  }

  Future<void> _createV9Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS non_stock_bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_name TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        items_json TEXT NOT NULL DEFAULT '[]',
        total_amount REAL NOT NULL DEFAULT 0,
        total_boxes INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_non_stock_bills_created_at ON non_stock_bills(created_at)',
    );
  }

  Future<void> _createV7Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS old_credit_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entry_no TEXT NOT NULL UNIQUE,
        customer_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        recorded_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_old_credit_entries_customer ON old_credit_entries(customer_id, recorded_at)',
    );
  }

  Future<void> _createV5Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS labor_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        voucher_no TEXT NOT NULL UNIQUE,
        worker_name TEXT NOT NULL,
        amount REAL NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'cash',
        category TEXT NOT NULL DEFAULT 'other',
        vendor_id INTEGER,
        vendor_name TEXT NOT NULL DEFAULT '',
        settlement_id INTEGER,
        notes TEXT NOT NULL DEFAULT '',
        paid_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_labor_payments_paid_at ON labor_payments(paid_at)',
    );
  }

  Future<void> _createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS fruit_catalog (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        name_si TEXT NOT NULL DEFAULT '',
        name_en TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sale_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_no TEXT NOT NULL UNIQUE,
        sale_id INTEGER NOT NULL,
        invoice_no TEXT NOT NULL,
        sale_item_id INTEGER NOT NULL,
        batch_id INTEGER NOT NULL,
        batch_code TEXT NOT NULL,
        vendor_id INTEGER NOT NULL,
        customer_id INTEGER,
        customer_name TEXT NOT NULL,
        fruit_name TEXT NOT NULL,
        weight_kg REAL NOT NULL,
        crates INTEGER NOT NULL DEFAULT 0,
        unit_price REAL NOT NULL,
        return_amount REAL NOT NULL,
        commission_reversed REAL NOT NULL,
        vendor_deducted REAL NOT NULL,
        refund_mode TEXT NOT NULL,
        restock_batch INTEGER NOT NULL DEFAULT 1,
        reason TEXT NOT NULL DEFAULT '',
        settlement_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (sale_id) REFERENCES sales(id) ON DELETE CASCADE,
        FOREIGN KEY (sale_item_id) REFERENCES sale_items(id) ON DELETE CASCADE,
        FOREIGN KEY (batch_id) REFERENCES fruit_batches(id) ON DELETE RESTRICT,
        FOREIGN KEY (vendor_id) REFERENCES vendors(id) ON DELETE RESTRICT,
        FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE SET NULL,
        FOREIGN KEY (settlement_id) REFERENCES vendor_settlements(id) ON DELETE SET NULL
      )
    ''');

    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sale_returns_sale ON sale_returns(sale_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sale_returns_vendor ON sale_returns(vendor_id, settlement_id)');

    // Seed default fruits if table is empty
    final existing = await db.rawQuery('SELECT COUNT(*) AS cnt FROM fruit_catalog');
    final count = (existing.first['cnt'] as num?)?.toInt() ?? 0;
    if (count == 0) {
      final now = DateTime.now().toIso8601String();
      for (final raw in FruitBatch.commonFruitSuggestions) {
        final item = FruitCatalogItem.fromMap({
          'name': raw,
          'created_at': now,
        });
        await db.insert(
          'fruit_catalog',
          {
            'name': item.name,
            'name_si': item.nameSi,
            'name_en': item.nameEn,
            'created_at': now,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    }
  }

  // -------------------- FRUIT CATALOG --------------------

  Future<List<FruitCatalogItem>> getFruitCatalog() async {
    final db = await database;
    final rows =
        await db.query('fruit_catalog', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(FruitCatalogItem.fromMap).toList();
  }

  Future<int> insertFruit({
    required String nameSi,
    required String nameEn,
  }) async {
    final db = await database;
    final combined = FruitCatalogItem.combineNames(nameSi, nameEn);
    return db.insert(
      'fruit_catalog',
      {
        'name': combined,
        'name_si': nameSi.trim(),
        'name_en': nameEn.trim(),
        'created_at': DateTime.now().toIso8601String(),
      },
    );
  }

  Future<int> updateFruit(FruitCatalogItem item) async {
    final db = await database;
    final combined = FruitCatalogItem.combineNames(item.nameSi, item.nameEn);
    return db.update(
      'fruit_catalog',
      {
        'name': combined,
        'name_si': item.nameSi.trim(),
        'name_en': item.nameEn.trim(),
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteFruit(int id) async {
    final db = await database;
    await db.delete('fruit_catalog', where: 'id = ?', whereArgs: [id]);
  }

  // -------------------- VENDORS --------------------

  Future<List<Vendor>> getVendors() async {
    final db = await database;
    final rows = await db.query('vendors', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(Vendor.fromMap).toList();
  }

  Future<int> insertVendor(Vendor vendor) async {
    final db = await database;
    return db.insert('vendors', vendor.toMap());
  }

  Future<int> updateVendor(Vendor vendor) async {
    final db = await database;
    return db.update(
      'vendors',
      vendor.toMap(),
      where: 'id = ?',
      whereArgs: [vendor.id],
    );
  }

  Future<void> deleteVendor(int vendorId) async {
    final db = await database;
    await db.delete('vendors', where: 'id = ?', whereArgs: [vendorId]);
  }

  // -------------------- BATCHES / STOCK IN --------------------

  static String formatBatchVendorPrefix(String? vendorName, StockSource source) {
    final cleaned = (vendorName ?? '')
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9\u0D80-\u0DFF]+'), '');
    if (cleaned.isNotEmpty) {
      return cleaned.length > 10
          ? cleaned.substring(0, 10).toUpperCase()
          : cleaned.toUpperCase();
    }
    return source == StockSource.purchased ? 'PUR' : 'LOT';
  }

  /// Generates Batch ID formatted as `VendorName-MM/DD-NN` (e.g. `UG-12/14-03`).
  Future<String> generateNextBatchCode({
    StockSource source = StockSource.vendor,
    String? vendorName,
  }) async {
    final db = await database;
    final now = DateTime.now();
    final datePart =
        '${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';
    final tag = formatBatchVendorPrefix(vendorName, source);
    final prefix = '$tag-$datePart-';
    final rows = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM fruit_batches WHERE batch_code LIKE ?',
      ['$prefix%'],
    );
    final count = (rows.first['cnt'] as num?)?.toInt() ?? 0;
    return '$prefix${(count + 1).toString().padLeft(2, '0')}';
  }

  Future<List<FruitBatch>> getPurchasedBatches({DateTime? date}) async {
    final db = await database;
    String dateFilter = '';
    final args = <Object?>[];
    if (date != null) {
      final start = DateTime(date.year, date.month, date.day);
      final end = start.add(const Duration(days: 1));
      dateFilter = 'AND b.received_at >= ? AND b.received_at < ?';
      args.addAll([start.toIso8601String(), end.toIso8601String()]);
    }
    final rows = await db.rawQuery('''
      SELECT b.*, v.name AS vendor_name, v.area AS vendor_area
      FROM fruit_batches b
      INNER JOIN vendors v ON v.id = b.vendor_id
      WHERE b.stock_source = 'purchased' $dateFilter
      ORDER BY b.received_at DESC, b.id DESC
    ''', args);
    return rows.map(FruitBatch.fromMap).toList();
  }

  Future<List<FruitBatch>> getBatches({bool onlyAvailable = false}) async {
    final db = await database;
    final whereClause = onlyAvailable
        ? "WHERE b.is_closed = 0 AND ((b.stock_unit = 'boxes' AND b.remaining_crates > 0) OR (b.stock_unit != 'boxes' AND b.remaining_weight_kg > 0.001))"
        : '';
    final rows = await db.rawQuery('''
      SELECT b.*, v.name AS vendor_name, v.area AS vendor_area
      FROM fruit_batches b
      INNER JOIN vendors v ON v.id = b.vendor_id
      $whereClause
      ORDER BY b.received_at DESC, b.id DESC
    ''');
    return rows.map(FruitBatch.fromMap).toList();
  }

  Future<List<FruitBatch>> getBatchesForVendor(int vendorId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT b.*, v.name AS vendor_name, v.area AS vendor_area
      FROM fruit_batches b
      INNER JOIN vendors v ON v.id = b.vendor_id
      WHERE b.vendor_id = ?
      ORDER BY b.received_at DESC, b.id DESC
    ''', [vendorId]);
    return rows.map(FruitBatch.fromMap).toList();
  }

  Future<int> insertBatch(FruitBatch batch) async {
    final db = await database;
    return db.insert('fruit_batches', batch.toMap());
  }

  Future<int> updateBatch(FruitBatch batch) async {
    final db = await database;
    return db.update(
      'fruit_batches',
      batch.toMap(),
      where: 'id = ?',
      whereArgs: [batch.id],
    );
  }

  Future<void> closeBatch(int batchId) async {
    final db = await database;
    await db.update(
      'fruit_batches',
      {'is_closed': 1},
      where: 'id = ?',
      whereArgs: [batchId],
    );
  }

  /// Clears remaining stock in a batch by recording it as Damage Stock (included on Vendor Settlement Bill).
  Future<void> markBatchAsDamage({
    required int batchId,
    String damageNotes = '',
  }) async {
    final db = await database;
    final rows = await db.query(
      'fruit_batches',
      where: 'id = ?',
      whereArgs: [batchId],
    );
    if (rows.isEmpty) return;
    final b = FruitBatch.fromMap(rows.first);
    final addKg = b.isBoxes ? 0.0 : b.remainingWeightKg;
    final addBoxes = b.isBoxes ? b.remainingCrates : 0;
    final mergedNote = damageNotes.trim().isNotEmpty
        ? damageNotes.trim()
        : (b.damageNotes.trim().isNotEmpty ? b.damageNotes.trim() : 'Damage');
    await db.update(
      'fruit_batches',
      {
        'damaged_weight_kg':
            double.parse((b.damagedWeightKg + addKg).toStringAsFixed(3)),
        'damaged_crates': b.damagedCrates + addBoxes,
        'damage_notes': mergedNote,
        'remaining_weight_kg': 0.0,
        'remaining_crates': 0,
        'is_closed': 1,
      },
      where: 'id = ?',
      whereArgs: [batchId],
    );
  }

  /// Clears remaining stock in a batch without recording damage.
  /// Deletes the batch if it has no sales/returns, or closes it with 0 remaining otherwise.
  Future<void> clearOrRemoveBatch(int batchId) async {
    final db = await database;
    final saleRefs = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM sale_items WHERE batch_id = ?',
      [batchId],
    );
    final retRefs = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM sale_returns WHERE batch_id = ?',
      [batchId],
    );
    final hasRefs = ((saleRefs.first['cnt'] as num?)?.toInt() ?? 0) > 0 ||
        ((retRefs.first['cnt'] as num?)?.toInt() ?? 0) > 0;
    if (!hasRefs) {
      await db.delete('fruit_batches', where: 'id = ?', whereArgs: [batchId]);
    } else {
      await db.update(
        'fruit_batches',
        {
          'remaining_weight_kg': 0.0,
          'remaining_crates': 0,
          'is_closed': 1,
        },
        where: 'id = ?',
        whereArgs: [batchId],
      );
    }
  }

  Future<List<FruitBatch>> getUnsettledDamagedBatchesForVendor(
      int vendorId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT b.*, v.name AS vendor_name, v.area AS vendor_area
      FROM fruit_batches b
      INNER JOIN vendors v ON v.id = b.vendor_id
      WHERE b.vendor_id = ?
        AND b.damage_settlement_id IS NULL
        AND COALESCE(b.stock_source, 'vendor') != 'purchased'
        AND (COALESCE(b.damaged_weight_kg, 0) > 0.001 OR COALESCE(b.damaged_crates, 0) > 0)
      ORDER BY b.received_at DESC, b.id DESC
    ''', [vendorId]);
    return rows.map(FruitBatch.fromMap).toList();
  }

  // -------------------- CUSTOMERS --------------------

  Future<List<Customer>> getCustomers() async {
    final db = await database;
    final rows =
        await db.query('customers', orderBy: 'name COLLATE NOCASE ASC');
    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer?> getCustomerById(int id) async {
    final db = await database;
    final rows = await db.query('customers', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Customer.fromMap(rows.first);
  }

  Future<int> insertCustomer(Customer customer) async {
    final db = await database;
    return db.insert('customers', customer.toMap());
  }

  Future<int> updateCustomer(Customer customer) async {
    final db = await database;
    return db.update(
      'customers',
      customer.toMap(),
      where: 'id = ?',
      whereArgs: [customer.id],
    );
  }

  /// Removes a customer record while detaching historical sales/payments so past bills stay intact.
  Future<void> deleteCustomer(int customerId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.rawUpdate(
        'UPDATE sales SET customer_id = NULL WHERE customer_id = ?',
        [customerId],
      );
      await txn.rawUpdate(
        'UPDATE sale_returns SET customer_id = NULL WHERE customer_id = ?',
        [customerId],
      );
      await txn.rawUpdate(
        'UPDATE credit_payments SET customer_id = NULL WHERE customer_id = ?',
        [customerId],
      );
      await txn.rawUpdate(
        'UPDATE old_credit_entries SET customer_id = NULL WHERE customer_id = ?',
        [customerId],
      );
      await txn.delete('customers', where: 'id = ?', whereArgs: [customerId]);
    });
  }

  // -------------------- POS SALES --------------------

  Future<String> generateNextInvoiceNo() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT MAX(id) AS max_id FROM sales');
    final maxId = (rows.first['max_id'] as num?)?.toInt() ?? 0;
    return '#INV-${10001 + maxId}';
  }

  Future<Sale> createSale(Sale sale) async {
    final db = await database;
    return db.transaction((txn) async {
      for (final item in sale.items) {
        final batchRows = await txn.query(
          'fruit_batches',
          where: 'id = ?',
          whereArgs: [item.batchId],
        );
        if (batchRows.isEmpty) {
          throw StateError('Batch ${item.batchCode} not found.');
        }
        final stockUnit =
            StockUnit.fromDb(batchRows.first['stock_unit'] as String?);
        final remainingKg =
            (batchRows.first['remaining_weight_kg'] as num).toDouble();
        final remainingCrates =
            (batchRows.first['remaining_crates'] as num).toInt();

        if (stockUnit == StockUnit.boxes) {
          if (item.crates <= 0 || item.crates > remainingCrates) {
            throw StateError(
                'Insufficient stock in ${item.batchCode}: available $remainingCrates Boxes');
          }
          final newCrates = (remainingCrates - item.crates).clamp(0, remainingCrates);
          final isSoldOut = newCrates <= 0;
          await txn.update(
            'fruit_batches',
            {
              'remaining_crates': newCrates,
              'remaining_weight_kg': 0.0,
              'is_closed': isSoldOut ? 1 : 0,
            },
            where: 'id = ?',
            whereArgs: [item.batchId],
          );
        } else {
          if (item.weightKg > remainingKg + 0.001) {
            throw StateError(
                'Insufficient stock in ${item.batchCode}: available ${remainingKg.toStringAsFixed(2)} Kg');
          }

          final newWeight =
              (remainingKg - item.weightKg).clamp(0.0, double.infinity);
          final isSoldOut = newWeight <= 0.001;
          final newCrates = isSoldOut
              ? 0
              : (remainingCrates - item.crates).clamp(0, remainingCrates);

          await txn.update(
            'fruit_batches',
            {
              'remaining_weight_kg': isSoldOut ? 0.0 : newWeight,
              'remaining_crates': newCrates,
              'is_closed': isSoldOut ? 1 : 0,
            },
            where: 'id = ?',
            whereArgs: [item.batchId],
          );
        }
      }

      final saleId = await txn.insert('sales', sale.toMap());

      final savedItems = <SaleItem>[];
      for (final item in sale.items) {
        final itemWithSale = item.copyWith(saleId: saleId);
        final itemId = await txn.insert('sale_items', itemWithSale.toMap());
        savedItems.add(itemWithSale.copyWith(id: itemId));
      }

      if (sale.customerId != null && sale.balanceAmount > 0) {
        await txn.rawUpdate(
          'UPDATE customers SET outstanding_balance = outstanding_balance + ? WHERE id = ?',
          [sale.balanceAmount, sale.customerId],
        );
      }

      return Sale(
        id: saleId,
        invoiceNo: sale.invoiceNo,
        customerId: sale.customerId,
        customerName: sale.customerName,
        paymentMode: sale.paymentMode,
        isCheque: sale.isCheque,
        chequeNo: sale.chequeNo,
        includePreviousBalance: sale.includePreviousBalance,
        previousCustomerBalance: sale.previousCustomerBalance,
        laborCharge: sale.laborCharge,
        transportCharge: sale.transportCharge,
        discount: sale.discount,
        totalAmount: sale.totalAmount,
        paidAmount: sale.paidAmount,
        balanceAmount: sale.balanceAmount,
        settledCreditAmount: sale.settledCreditAmount,
        commissionTotal: sale.commissionTotal,
        notes: sale.notes,
        createdAt: sale.createdAt,
        items: savedItems,
      );
    });
  }

  Future<List<Sale>> getSales({
    int limit = 100,
    bool excludeReturned = false,
  }) async {
    final db = await database;
    final saleRows = await db.query(
      'sales',
      where: excludeReturned
          ? 'id NOT IN (SELECT DISTINCT sale_id FROM sale_returns)'
          : null,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    if (saleRows.isEmpty) return [];

    final sales = <Sale>[];
    for (final row in saleRows) {
      final saleId = row['id'] as int;
      final itemRows = await db.rawQuery('''
        SELECT si.*, v.name AS vendor_name
        FROM sale_items si
        LEFT JOIN vendors v ON v.id = si.vendor_id
        WHERE si.sale_id = ?
      ''', [saleId]);
      final items = itemRows.map(SaleItem.fromMap).toList();
      sales.add(Sale.fromMap(row, items: items));
    }
    return sales;
  }

  Future<List<Sale>> getSalesForDate(DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    final saleRows = await db.query(
      'sales',
      where: 'created_at >= ? AND created_at < ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'created_at DESC, id DESC',
    );
    final sales = <Sale>[];
    for (final row in saleRows) {
      final saleId = row['id'] as int;
      final itemRows = await db.rawQuery('''
        SELECT si.*, v.name AS vendor_name
        FROM sale_items si
        LEFT JOIN vendors v ON v.id = si.vendor_id
        WHERE si.sale_id = ?
      ''', [saleId]);
      sales.add(
        Sale.fromMap(row, items: itemRows.map(SaleItem.fromMap).toList()),
      );
    }
    return sales;
  }

  Future<List<Sale>> getSalesForCustomer(int customerId) async {
    final db = await database;
    final saleRows = await db.query(
      'sales',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'created_at DESC, id DESC',
    );
    final sales = <Sale>[];
    for (final row in saleRows) {
      final saleId = row['id'] as int;
      final itemRows = await db.rawQuery('''
        SELECT si.*, v.name AS vendor_name
        FROM sale_items si
        LEFT JOIN vendors v ON v.id = si.vendor_id
        WHERE si.sale_id = ?
      ''', [saleId]);
      sales.add(
          Sale.fromMap(row, items: itemRows.map(SaleItem.fromMap).toList()));
    }
    return sales;
  }

  // -------------------- SALE RETURNS --------------------

  Future<String> generateNextReturnNo() async {
    final db = await database;
    final rows =
        await db.rawQuery('SELECT MAX(id) AS max_id FROM sale_returns');
    final maxId = (rows.first['max_id'] as num?)?.toInt() ?? 0;
    return '#RET-${1001 + maxId}';
  }

  Future<double> getReturnedWeightForItem(int saleItemId) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(weight_kg), 0) AS returned_kg FROM sale_returns WHERE sale_item_id = ?',
      [saleItemId],
    );
    return (rows.first['returned_kg'] as num).toDouble();
  }

  Future<int> getReturnedCratesForItem(int saleItemId) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(crates), 0) AS returned_crates FROM sale_returns WHERE sale_item_id = ?',
      [saleItemId],
    );
    return (rows.first['returned_crates'] as num).toInt();
  }

  Future<SaleReturn> createSaleReturn({
    required Sale sale,
    required SaleItem item,
    required double weightKg,
    required int crates,
    required ReturnRefundMode refundMode,
    required bool restockBatch,
    required double commissionPercent,
    String reason = '',
  }) async {
    final db = await database;
    final returnNo = await generateNextReturnNo();
    final isPricedByBox = item.pricedByBox;

    return db.transaction((txn) async {
      final retRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(weight_kg), 0) AS returned_kg, COALESCE(SUM(crates), 0) AS returned_crates FROM sale_returns WHERE sale_item_id = ?',
        [item.id],
      );
      final alreadyReturnedKg = (retRows.first['returned_kg'] as num).toDouble();
      final alreadyReturnedCrates =
          (retRows.first['returned_crates'] as num).toInt();

      final double returnAmount;
      if (isPricedByBox) {
        final maxBoxes = item.crates - alreadyReturnedCrates;
        if (crates <= 0 || crates > maxBoxes) {
          throw StateError(
              'Return boxes exceed returnable quantity ($maxBoxes Boxes available).');
        }
        returnAmount =
            double.parse((crates * item.unitPrice).toStringAsFixed(2));
      } else {
        final maxReturnable = item.weightKg - alreadyReturnedKg;
        if (weightKg <= 0 || weightKg > maxReturnable + 0.001) {
          throw StateError(
              'Return weight exceeds returnable quantity (${maxReturnable.toStringAsFixed(2)} Kg available).');
        }
        returnAmount =
            double.parse((weightKg * item.unitPrice).toStringAsFixed(2));
      }

      final ratio = item.lineTotal > 0.0001
          ? (returnAmount / item.lineTotal).clamp(0.0, 1.0)
          : 0.0;
      final commissionReversed = double.parse(
          (item.commissionAmount * ratio).toStringAsFixed(2));
      final vendorDeducted = double.parse(
          (item.vendorAmount * ratio).toStringAsFixed(2));

      final saleReturn = SaleReturn(
        returnNo: returnNo,
        saleId: sale.id!,
        invoiceNo: sale.invoiceNo,
        saleItemId: item.id!,
        batchId: item.batchId,
        batchCode: item.batchCode,
        vendorId: item.vendorId,
        vendorName: item.vendorName,
        customerId: sale.customerId,
        customerName: sale.customerName,
        fruitName: item.fruitName,
        weightKg: weightKg,
        crates: crates,
        unitPrice: item.unitPrice,
        returnAmount: returnAmount,
        commissionReversed: commissionReversed,
        vendorDeducted: vendorDeducted,
        refundMode: refundMode,
        restockBatch: restockBatch,
        reason: reason.trim(),
        createdAt: DateTime.now(),
      );

      final id = await txn.insert('sale_returns', saleReturn.toMap());

      if (restockBatch) {
        final batchRows = await txn.query(
          'fruit_batches',
          columns: ['stock_unit'],
          where: 'id = ?',
          whereArgs: [item.batchId],
        );
        final stockUnit = batchRows.isNotEmpty
            ? StockUnit.fromDb(batchRows.first['stock_unit'] as String?)
            : StockUnit.kg;

        if (stockUnit == StockUnit.boxes) {
          if (crates > 0) {
            await txn.rawUpdate(
              '''
              UPDATE fruit_batches
              SET remaining_crates = remaining_crates + ?,
                  is_closed = 0
              WHERE id = ?
              ''',
              [crates, item.batchId],
            );
          }
        } else {
          if (weightKg > 0) {
            await txn.rawUpdate(
              '''
              UPDATE fruit_batches
              SET remaining_weight_kg = remaining_weight_kg + ?,
                  remaining_crates = remaining_crates + ?,
                  is_closed = 0
              WHERE id = ?
              ''',
              [weightKg, crates, item.batchId],
            );
          }
        }
      }

      if (refundMode == ReturnRefundMode.reduceCredit &&
          sale.customerId != null) {
        final custRows = await txn.query(
          'customers',
          where: 'id = ?',
          whereArgs: [sale.customerId],
        );
        if (custRows.isNotEmpty) {
          final currentBal =
              (custRows.first['outstanding_balance'] as num).toDouble();
          final newBal =
              (currentBal - returnAmount).clamp(0.0, double.infinity);
          await txn.update(
            'customers',
            {'outstanding_balance': newBal},
            where: 'id = ?',
            whereArgs: [sale.customerId],
          );
          await _reconcileCustomerBills(txn, sale.customerId!, newBal);
        }
      }

      return SaleReturn(
        id: id,
        returnNo: saleReturn.returnNo,
        saleId: saleReturn.saleId,
        invoiceNo: saleReturn.invoiceNo,
        saleItemId: saleReturn.saleItemId,
        batchId: saleReturn.batchId,
        batchCode: saleReturn.batchCode,
        vendorId: saleReturn.vendorId,
        vendorName: saleReturn.vendorName,
        customerId: saleReturn.customerId,
        customerName: saleReturn.customerName,
        fruitName: saleReturn.fruitName,
        weightKg: saleReturn.weightKg,
        crates: saleReturn.crates,
        unitPrice: saleReturn.unitPrice,
        returnAmount: saleReturn.returnAmount,
        commissionReversed: saleReturn.commissionReversed,
        vendorDeducted: saleReturn.vendorDeducted,
        refundMode: saleReturn.refundMode,
        restockBatch: saleReturn.restockBatch,
        reason: saleReturn.reason,
        createdAt: saleReturn.createdAt,
      );
    });
  }

  Future<List<SaleReturn>> getSaleReturns({int? saleId, int limit = 100}) async {
    final db = await database;
    final where = saleId != null ? 'WHERE sr.sale_id = ?' : '';
    final args = saleId != null ? [saleId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT sr.*, v.name AS vendor_name
      FROM sale_returns sr
      LEFT JOIN vendors v ON v.id = sr.vendor_id
      $where
      ORDER BY sr.created_at DESC, sr.id DESC
      LIMIT $limit
    ''', args);
    return rows.map(SaleReturn.fromMap).toList();
  }

  Future<List<SaleReturn>> getSaleReturnsForDate(DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    final rows = await db.rawQuery('''
      SELECT sr.*, v.name AS vendor_name
      FROM sale_returns sr
      LEFT JOIN vendors v ON v.id = sr.vendor_id
      WHERE sr.created_at >= ? AND sr.created_at < ?
      ORDER BY sr.created_at DESC, sr.id DESC
    ''', [start.toIso8601String(), end.toIso8601String()]);
    return rows.map(SaleReturn.fromMap).toList();
  }

  Future<List<LaborPayment>> getLaborPaymentsForDate(DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    final rows = await db.query(
      'labor_payments',
      where: 'paid_at >= ? AND paid_at < ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'paid_at DESC, id DESC',
    );
    return rows.map(LaborPayment.fromMap).toList();
  }

  Future<List<CreditPayment>> getCreditPaymentsForDate(DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    final rows = await db.rawQuery('''
      SELECT cp.*, c.name AS customer_name
      FROM credit_payments cp
      INNER JOIN customers c ON c.id = cp.customer_id
      WHERE cp.paid_at >= ? AND cp.paid_at < ?
      ORDER BY cp.paid_at DESC, cp.id DESC
    ''', [start.toIso8601String(), end.toIso8601String()]);
    return rows.map(CreditPayment.fromMap).toList();
  }

  // -------------------- OLD CREDIT HISTORY ENTRIES --------------------

  Future<String> generateNextOldCreditNo() async {
    final db = await database;
    final rows =
        await db.rawQuery('SELECT MAX(id) AS max_id FROM old_credit_entries');
    final maxId = (rows.first['max_id'] as num?)?.toInt() ?? 0;
    return '#OC-${1001 + maxId}';
  }

  Future<OldCreditEntry> recordOldCreditEntry({
    required Customer customer,
    required double amount,
    String notes = '',
    DateTime? recordedAt,
  }) async {
    final db = await database;
    final entryNo = await generateNextOldCreditNo();
    final when = recordedAt ?? DateTime.now();
    return db.transaction((txn) async {
      final entry = OldCreditEntry(
        entryNo: entryNo,
        customerId: customer.id!,
        customerName: customer.displayLabel,
        amount: double.parse(amount.toStringAsFixed(2)),
        notes: notes.trim(),
        recordedAt: when,
      );
      final id = await txn.insert('old_credit_entries', entry.toMap());
      await txn.rawUpdate(
        'UPDATE customers SET outstanding_balance = outstanding_balance + ? WHERE id = ?',
        [entry.amount, customer.id],
      );
      return OldCreditEntry(
        id: id,
        entryNo: entry.entryNo,
        customerId: entry.customerId,
        customerName: entry.customerName,
        amount: entry.amount,
        notes: entry.notes,
        recordedAt: entry.recordedAt,
      );
    });
  }

  Future<List<OldCreditEntry>> getOldCreditEntries({int? customerId}) async {
    final db = await database;
    final where = customerId != null ? 'WHERE oc.customer_id = ?' : '';
    final args = customerId != null ? [customerId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT oc.*, c.name AS customer_name
      FROM old_credit_entries oc
      INNER JOIN customers c ON c.id = oc.customer_id
      $where
      ORDER BY oc.recorded_at DESC, oc.id DESC
    ''', args);
    return rows.map(OldCreditEntry.fromMap).toList();
  }

  // -------------------- CREDIT PAYMENTS --------------------

  Future<String> generateNextLaborVoucherNo() async {
    final db = await database;
    final rows =
        await db.rawQuery('SELECT MAX(id) AS max_id FROM labor_payments');
    final maxId = (rows.first['max_id'] as num?)?.toInt() ?? 0;
    return '#LB-${1001 + maxId}';
  }

  Future<LaborPayment> insertLaborPayment({
    required String workerName,
    required double amount,
    String paymentMethod = 'cash',
    String category = 'other',
    int? vendorId,
    String vendorName = '',
    int? settlementId,
    String notes = '',
  }) async {
    final db = await database;
    final voucherNo = await generateNextLaborVoucherNo();
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';
    final payment = LaborPayment(
      voucherNo: voucherNo,
      workerName: workerName.trim(),
      amount: amount,
      paymentMethod: method,
      category: category,
      vendorId: vendorId,
      vendorName: vendorName.trim(),
      settlementId: settlementId,
      notes: notes.trim(),
      paidAt: DateTime.now(),
    );
    final id = await db.insert('labor_payments', payment.toMap());
    return LaborPayment(
      id: id,
      voucherNo: payment.voucherNo,
      workerName: payment.workerName,
      amount: payment.amount,
      paymentMethod: payment.paymentMethod,
      category: payment.category,
      vendorId: payment.vendorId,
      vendorName: payment.vendorName,
      settlementId: payment.settlementId,
      notes: payment.notes,
      paidAt: payment.paidAt,
    );
  }

  Future<List<LaborPayment>> getUnsettledVendorLaborCharges(int vendorId) async {
    final db = await database;
    final rows = await db.query(
      'labor_payments',
      where:
          "vendor_id = ? AND category = 'vendor_labor' AND settlement_id IS NULL",
      whereArgs: [vendorId],
      orderBy: 'paid_at ASC, id ASC',
    );
    return rows.map(LaborPayment.fromMap).toList();
  }

  // -------------------- NON-STOCK BILLS HISTORY --------------------

  Future<NonStockBillRecord> insertNonStockBill(NonStockBillRecord record) async {
    final db = await database;
    final id = await db.insert('non_stock_bills', record.toMap());
    return NonStockBillRecord(
      id: id,
      customerName: record.customerName,
      notes: record.notes,
      items: record.items,
      totalAmount: record.totalAmount,
      totalBoxes: record.totalBoxes,
      createdAt: record.createdAt,
    );
  }

  Future<List<NonStockBillRecord>> getNonStockBills({DateTime? date}) async {
    final db = await database;
    if (date != null) {
      final start = DateTime(date.year, date.month, date.day);
      final end = start.add(const Duration(days: 1));
      final rows = await db.query(
        'non_stock_bills',
        where: 'created_at >= ? AND created_at < ?',
        whereArgs: [start.toIso8601String(), end.toIso8601String()],
        orderBy: 'created_at DESC, id DESC',
      );
      return rows.map(NonStockBillRecord.fromMap).toList();
    }
    final rows = await db.query(
      'non_stock_bills',
      orderBy: 'created_at DESC, id DESC',
      limit: 200,
    );
    return rows.map(NonStockBillRecord.fromMap).toList();
  }

  Future<void> deleteNonStockBill(int id) async {
    final db = await database;
    await db.delete('non_stock_bills', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<LaborPayment>> getLaborPayments({int limit = 50}) async {
    final db = await database;
    final rows = await db.query(
      'labor_payments',
      orderBy: 'paid_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(LaborPayment.fromMap).toList();
  }

  Future<String> generateNextCreditReceiptNo() async {
    final db = await database;
    final rows =
        await db.rawQuery('SELECT MAX(id) AS max_id FROM credit_payments');
    final maxId = (rows.first['max_id'] as num?)?.toInt() ?? 0;
    return '#CR-${1001 + maxId}';
  }

  Future<CreditPayment> recordCreditPayment({
    required Customer customer,
    required double amount,
    String notes = '',
  }) async {
    final db = await database;
    final receiptNo = await generateNextCreditReceiptNo();
    return db.transaction((txn) async {
      final custRows = await txn.query(
        'customers',
        where: 'id = ?',
        whereArgs: [customer.id],
      );
      final currentBalance =
          (custRows.first['outstanding_balance'] as num).toDouble();
      final remaining = (currentBalance - amount).clamp(0.0, double.infinity);

      final payment = CreditPayment(
        receiptNo: receiptNo,
        customerId: customer.id!,
        customerName: customer.displayLabel,
        amount: amount,
        previousBalance: currentBalance,
        remainingBalance: remaining,
        notes: notes,
        paidAt: DateTime.now(),
      );

      final id = await txn.insert('credit_payments', payment.toMap());
      await txn.update(
        'customers',
        {'outstanding_balance': remaining},
        where: 'id = ?',
        whereArgs: [customer.id],
      );

      // Reconcile this customer's credit bills against their actual remaining balance
      // (newest bills retain up to `remaining` due; older bills & all bills when remaining == 0 are marked Settled).
      await _reconcileCustomerBills(txn, customer.id!, remaining);

      return CreditPayment(
        id: id,
        receiptNo: payment.receiptNo,
        customerId: payment.customerId,
        customerName: payment.customerName,
        amount: payment.amount,
        previousBalance: payment.previousBalance,
        remainingBalance: payment.remainingBalance,
        notes: payment.notes,
        paidAt: payment.paidAt,
      );
    });
  }

  /// Ensures a customer's credit bills (`settled_credit_amount`) always match their
  /// actual `customers.outstanding_balance`. Walks newest-first keeping up to `outstandingBalance`
  /// open; when `outstandingBalance <= 0`, every bill is marked Settled.
  Future<void> _reconcileCustomerBills(
    DatabaseExecutor executor,
    int customerId,
    double outstandingBalance,
  ) async {
    final salesRows = await executor.rawQuery('''
      SELECT id, balance_amount, COALESCE(settled_credit_amount, 0) AS settled_credit_amount
      FROM sales
      WHERE customer_id = ? AND balance_amount > 0.001
      ORDER BY created_at DESC, id DESC
    ''', [customerId]);

    double leftOpen = outstandingBalance.clamp(0.0, double.infinity);
    for (final row in salesRows) {
      final saleId = row['id'] as int;
      final bal = (row['balance_amount'] as num).toDouble();
      final curSettled = (row['settled_credit_amount'] as num).toDouble();
      final desiredOpen = leftOpen >= bal ? bal : leftOpen;
      final desiredSettled =
          double.parse((bal - desiredOpen).clamp(0.0, bal).toStringAsFixed(2));
      leftOpen = (leftOpen - desiredOpen).clamp(0.0, double.infinity);
      if ((curSettled - desiredSettled).abs() > 0.009) {
        await executor.update(
          'sales',
          {'settled_credit_amount': desiredSettled},
          where: 'id = ?',
          whereArgs: [saleId],
        );
      }
    }
  }

  /// Self-heals any legacy credit bills whose customer balance was already settled.
  Future<void> reconcileAllCustomerBills() async {
    final db = await database;
    final custs = await db.query('customers', columns: ['id', 'outstanding_balance']);
    for (final c in custs) {
      final cid = c['id'] as int;
      final bal = (c['outstanding_balance'] as num).toDouble();
      await _reconcileCustomerBills(db, cid, bal);
    }
  }

  Future<List<CreditPayment>> getCreditPayments({int? customerId}) async {
    final db = await database;
    final where = customerId != null ? 'WHERE cp.customer_id = ?' : '';
    final args = customerId != null ? [customerId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT cp.*, c.name AS customer_name
      FROM credit_payments cp
      INNER JOIN customers c ON c.id = cp.customer_id
      $where
      ORDER BY cp.paid_at DESC, cp.id DESC
    ''', args);
    return rows.map(CreditPayment.fromMap).toList();
  }

  // -------------------- VENDOR SETTLEMENTS --------------------

  Future<List<VendorUnsettledSummary>> getVendorUnsettledSummaries() async {
    final db = await database;
    final vendors = await getVendors();
    final summaries = <VendorUnsettledSummary>[];

    for (final vendor in vendors) {
      final itemRows = await db.rawQuery('''
        SELECT si.*, v.name AS vendor_name
        FROM sale_items si
        INNER JOIN fruit_batches fb ON fb.id = si.batch_id
        LEFT JOIN vendors v ON v.id = si.vendor_id
        WHERE si.vendor_id = ?
          AND si.settlement_id IS NULL
          AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
      ''', [vendor.id]);

      final retRows = await db.rawQuery('''
        SELECT sr.*, v.name AS vendor_name
        FROM sale_returns sr
        INNER JOIN fruit_batches fb ON fb.id = sr.batch_id
        LEFT JOIN vendors v ON v.id = sr.vendor_id
        WHERE sr.vendor_id = ?
          AND sr.settlement_id IS NULL
          AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
      ''', [vendor.id]);

      final stockRows = await db.rawQuery('''
        SELECT
          COALESCE(SUM(CASE WHEN stock_unit != 'boxes' THEN remaining_weight_kg ELSE 0 END), 0) AS rem_kg,
          COALESCE(SUM(CASE WHEN stock_unit = 'boxes' THEN remaining_crates ELSE 0 END), 0) AS rem_boxes
        FROM fruit_batches
        WHERE vendor_id = ? AND is_closed = 0 AND COALESCE(stock_source, 'vendor') != 'purchased'
      ''', [vendor.id]);

      final items = itemRows.map(SaleItem.fromMap).toList();
      final returns = retRows.map(SaleReturn.fromMap).toList();
      final netted = _netVendorItemsAndReturns(items, returns);

      double gross = 0;
      double comm = 0;
      double payable = 0;
      for (final si in netted.activeItems) {
        gross += si.lineTotal;
        comm += si.commissionAmount;
        payable += si.vendorAmount;
      }
      for (final sr in netted.postSettlementReturns) {
        gross -= sr.returnAmount;
        comm -= sr.commissionReversed;
        payable -= sr.vendorDeducted;
      }

      summaries.add(VendorUnsettledSummary(
        vendor: vendor,
        unsettledGrossSales: gross.clamp(0.0, double.infinity),
        unsettledCommission: comm.clamp(0.0, double.infinity),
        unsettledPayable: payable.clamp(0.0, double.infinity),
        remainingStockKg: (stockRows.first['rem_kg'] as num).toDouble(),
        remainingStockBoxes: (stockRows.first['rem_boxes'] as num).toInt(),
        unsettledItemCount: netted.activeItems.length,
      ));
    }
    return summaries;
  }

  /// Nets unsettled sale items against their returns so fully returned items are
  /// completely removed from Vendor Settlement & Vendor Statement, partially returned
  /// items show only their net remaining qty/amount, and returns against previously
  /// settled items are preserved separately in `postSettlementReturns`.
  ({List<SaleItem> activeItems, List<SaleReturn> postSettlementReturns})
      _netVendorItemsAndReturns(
    List<SaleItem> items,
    List<SaleReturn> returns,
  ) {
    final retByItemId = <int, List<SaleReturn>>{};
    final itemIds = <int>{};
    for (final si in items) {
      if (si.id != null) itemIds.add(si.id!);
    }

    final postSettlementReturns = <SaleReturn>[];
    for (final sr in returns) {
      if (itemIds.contains(sr.saleItemId)) {
        retByItemId.putIfAbsent(sr.saleItemId, () => []).add(sr);
      } else {
        postSettlementReturns.add(sr);
      }
    }

    final activeItems = <SaleItem>[];
    for (final si in items) {
      final itemRets = si.id != null ? retByItemId[si.id!] : null;
      if (itemRets == null || itemRets.isEmpty) {
        activeItems.add(si);
        continue;
      }

      double retKg = 0;
      int retCrates = 0;
      double retAmt = 0;
      double retComm = 0;
      double retVend = 0;
      for (final r in itemRets) {
        retKg += r.weightKg;
        retCrates += r.crates;
        retAmt += r.returnAmount;
        retComm += r.commissionReversed;
        retVend += r.vendorDeducted;
      }

      final netKg = (si.weightKg - retKg).clamp(0.0, double.infinity);
      final netCrates = (si.crates - retCrates).clamp(0, 1 << 30);
      final netLine = (si.lineTotal - retAmt).clamp(0.0, double.infinity);
      final netComm =
          (si.commissionAmount - retComm).clamp(0.0, double.infinity);
      final netVend = (si.vendorAmount - retVend).clamp(0.0, double.infinity);

      final isFullyReturned = si.pricedByBox
          ? (netCrates <= 0 || netLine <= 0.01)
          : (netKg <= 0.001 || netLine <= 0.01);
      if (isFullyReturned) continue;

      activeItems.add(SaleItem(
        id: si.id,
        saleId: si.saleId,
        batchId: si.batchId,
        batchCode: si.batchCode,
        vendorId: si.vendorId,
        vendorName: si.vendorName,
        fruitName: si.fruitName,
        weightKg: double.parse(netKg.toStringAsFixed(3)),
        crates: netCrates,
        pricedByBox: si.pricedByBox,
        unitPrice: si.unitPrice,
        lineTotal: double.parse(netLine.toStringAsFixed(2)),
        commissionAmount: double.parse(netComm.toStringAsFixed(2)),
        vendorAmount: double.parse(netVend.toStringAsFixed(2)),
        settlementId: si.settlementId,
      ));
    }

    return (
      activeItems: activeItems,
      postSettlementReturns: postSettlementReturns,
    );
  }

  Future<String> generateNextSettlementNo() async {
    final db = await database;
    final rows =
        await db.rawQuery('SELECT MAX(id) AS max_id FROM vendor_settlements');
    final maxId = (rows.first['max_id'] as num?)?.toInt() ?? 0;
    return '#VS-${1001 + maxId}';
  }

  Future<VendorSettlement> settleVendor({
    required Vendor vendor,
    FruitBatch? batch,
    required double laborCharge,
    required double transportCharge,
    String paymentMethod = 'cash',
    String notes = '',
    List<SaleItem>? editedItems,
    Set<int>? onlyItemIds,
  }) async {
    final db = await database;
    final settlementNo = await generateNextSettlementNo();
    final method = paymentMethod == 'bank' ? 'bank' : 'cash';

    return db.transaction((txn) async {
      final batchClause = batch != null ? 'AND batch_id = ?' : '';
      final args = batch != null ? [vendor.id, batch.id] : [vendor.id];

      final rows = await txn.rawQuery('''
        SELECT si.*, v.name AS vendor_name
        FROM sale_items si
        INNER JOIN fruit_batches fb ON fb.id = si.batch_id
        LEFT JOIN vendors v ON v.id = si.vendor_id
        WHERE si.vendor_id = ?
          AND si.settlement_id IS NULL
          AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
          $batchClause
        ORDER BY si.id ASC
      ''', args);

      if (rows.isEmpty) {
        throw StateError('No unsettled sales found for this vendor.');
      }

      final retRows = await txn.rawQuery('''
        SELECT sr.*, v.name AS vendor_name
        FROM sale_returns sr
        INNER JOIN fruit_batches fb ON fb.id = sr.batch_id
        LEFT JOIN vendors v ON v.id = sr.vendor_id
        WHERE sr.vendor_id = ?
          AND sr.settlement_id IS NULL
          AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
          $batchClause
        ORDER BY sr.id ASC
      ''', args);

      var rawItems = rows.map(SaleItem.fromMap).toList();
      var rawReturns = retRows.map(SaleReturn.fromMap).toList();
      if (onlyItemIds != null && onlyItemIds.isNotEmpty) {
        rawItems = rawItems
            .where((it) => it.id != null && onlyItemIds.contains(it.id))
            .toList();
        rawReturns = rawReturns
            .where((rt) => onlyItemIds.contains(rt.saleItemId))
            .toList();
      }
      final netted = _netVendorItemsAndReturns(rawItems, rawReturns);

      if (netted.activeItems.isEmpty) {
        throw StateError('No unsettled sales found for this vendor.');
      }

      double gross = 0;
      double commission = 0;
      double vendorShare = 0;
      final itemIds = rawItems.map((e) => e.id!).toList();
      final returnIds = rawReturns.map((e) => e.id!).toList();
      final settledItems = (editedItems != null && editedItems.isNotEmpty)
          ? editedItems
          : netted.activeItems;
      final settledReturns = (editedItems != null && editedItems.isNotEmpty)
          ? <SaleReturn>[]
          : netted.postSettlementReturns;

      if (editedItems != null && editedItems.isNotEmpty) {
        for (final ed in editedItems) {
          if (ed.id != null) {
            await txn.update(
              'sale_items',
              {
                'weight_kg': ed.weightKg,
                'crates': ed.crates,
                'unit_price': ed.unitPrice,
                'line_total': ed.lineTotal,
                'commission_amount': ed.commissionAmount,
                'vendor_amount': ed.vendorAmount,
              },
              where: 'id = ?',
              whereArgs: [ed.id],
            );
          }
        }
      }

      for (final si in settledItems) {
        gross += si.lineTotal;
        commission += si.commissionAmount;
        vendorShare += si.vendorAmount;
      }

      for (final sr in settledReturns) {
        gross -= sr.returnAmount;
        commission -= sr.commissionReversed;
        vendorShare -= sr.vendorDeducted;
      }

      gross = gross.clamp(0.0, double.infinity);
      commission = commission.clamp(0.0, double.infinity);
      final netPayable = (vendorShare - laborCharge - transportCharge)
          .clamp(0.0, double.infinity);

      final settlement = VendorSettlement(
        settlementNo: settlementNo,
        vendorId: vendor.id!,
        vendorName: vendor.name,
        batchId: batch?.id,
        batchCode: batch?.batchCode,
        grossSales: gross,
        commissionAmount: commission,
        laborCharge: laborCharge,
        transportCharge: transportCharge,
        netPayable: netPayable,
        paymentMethod: method,
        notes: notes,
        settledAt: DateTime.now(),
      );

      final settlementId =
          await txn.insert('vendor_settlements', settlement.toMap());

      // Mark any unsettled Vendors Labor Charges for this vendor as settled
      await txn.rawUpdate(
        "UPDATE labor_payments SET settlement_id = ? WHERE vendor_id = ? AND category = 'vendor_labor' AND settlement_id IS NULL",
        [settlementId, vendor.id],
      );

      // If settled in CASH, automatically deduct from Cash in Hand & record in Other Payments
      if (method == 'cash' && netPayable > 0.001) {
        final maxLpRows =
            await txn.rawQuery('SELECT MAX(id) AS max_id FROM labor_payments');
        final maxLpId = (maxLpRows.first['max_id'] as num?)?.toInt() ?? 0;
        final lpVoucherNo = '#LB-${1001 + maxLpId}';
        await txn.insert('labor_payments', {
          'voucher_no': lpVoucherNo,
          'worker_name': 'Vendor Settlement: ${vendor.name} ($settlementNo)',
          'amount': double.parse(netPayable.toStringAsFixed(2)),
          'payment_method': 'cash',
          'category': 'vendor_settlement',
          'vendor_id': vendor.id,
          'vendor_name': vendor.name,
          'settlement_id': settlementId,
          'notes': notes.trim(),
          'paid_at': DateTime.now().toIso8601String(),
        });
      }

      final placeholders = List.filled(itemIds.length, '?').join(',');
      await txn.rawUpdate(
        'UPDATE sale_items SET settlement_id = ? WHERE id IN ($placeholders)',
        [settlementId, ...itemIds],
      );

      if (returnIds.isNotEmpty) {
        final retPlaceholders = List.filled(returnIds.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE sale_returns SET settlement_id = ? WHERE id IN ($retPlaceholders)',
          [settlementId, ...returnIds],
        );
      }

      // Attach unsettled Damage Stock batches for this vendor to this Vendor Settlement Bill
      final settledBatchIds = settledItems.map((e) => e.batchId).toSet();
      final dmgRows = await txn.rawQuery('''
        SELECT b.*, v.name AS vendor_name, v.area AS vendor_area
        FROM fruit_batches b
        INNER JOIN vendors v ON v.id = b.vendor_id
        WHERE b.vendor_id = ?
          AND b.damage_settlement_id IS NULL
          AND COALESCE(b.stock_source, 'vendor') != 'purchased'
          AND (COALESCE(b.damaged_weight_kg, 0) > 0.001 OR COALESCE(b.damaged_crates, 0) > 0)
        ORDER BY b.received_at ASC, b.id ASC
      ''', [vendor.id]);
      var damagedBatches = dmgRows.map(FruitBatch.fromMap).toList();
      if (onlyItemIds != null && onlyItemIds.isNotEmpty) {
        damagedBatches = damagedBatches
            .where((b) => b.id != null && settledBatchIds.contains(b.id))
            .toList();
      }
      if (damagedBatches.isNotEmpty) {
        final dmgIds = damagedBatches.map((e) => e.id!).toList();
        final dmgPlaceholders = List.filled(dmgIds.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE fruit_batches SET damage_settlement_id = ? WHERE id IN ($dmgPlaceholders)',
          [settlementId, ...dmgIds],
        );
      }

      return VendorSettlement(
        id: settlementId,
        settlementNo: settlement.settlementNo,
        vendorId: settlement.vendorId,
        vendorName: settlement.vendorName,
        batchId: settlement.batchId,
        batchCode: settlement.batchCode,
        grossSales: settlement.grossSales,
        commissionAmount: settlement.commissionAmount,
        laborCharge: settlement.laborCharge,
        transportCharge: settlement.transportCharge,
        netPayable: settlement.netPayable,
        paymentMethod: settlement.paymentMethod,
        notes: settlement.notes,
        settledAt: settlement.settledAt,
        items: settledItems,
        returns: settledReturns,
        damagedBatches: damagedBatches,
      );
    });
  }

  Future<List<VendorSettlement>> getVendorSettlements({int? vendorId}) async {
    final db = await database;
    final where = vendorId != null ? 'WHERE vs.vendor_id = ?' : '';
    final args = vendorId != null ? [vendorId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT vs.*, v.name AS vendor_name, fb.batch_code AS batch_code
      FROM vendor_settlements vs
      INNER JOIN vendors v ON v.id = vs.vendor_id
      LEFT JOIN fruit_batches fb ON fb.id = vs.batch_id
      $where
      ORDER BY vs.settled_at DESC, vs.id DESC
    ''', args);

    final result = <VendorSettlement>[];
    for (final row in rows) {
      final stId = row['id'] as int;
      final itemRows = await db.rawQuery('''
        SELECT si.*, v.name AS vendor_name
        FROM sale_items si
        LEFT JOIN vendors v ON v.id = si.vendor_id
        WHERE si.settlement_id = ?
        ORDER BY si.id ASC
      ''', [stId]);
      final retRows = await db.rawQuery('''
        SELECT sr.*, v.name AS vendor_name
        FROM sale_returns sr
        LEFT JOIN vendors v ON v.id = sr.vendor_id
        WHERE sr.settlement_id = ?
        ORDER BY sr.id ASC
      ''', [stId]);
      final dmgRows = await db.rawQuery('''
        SELECT b.*, v.name AS vendor_name, v.area AS vendor_area
        FROM fruit_batches b
        INNER JOIN vendors v ON v.id = b.vendor_id
        WHERE b.damage_settlement_id = ?
        ORDER BY b.id ASC
      ''', [stId]);
      final rawItems = itemRows.map(SaleItem.fromMap).toList();
      final rawReturns = retRows.map(SaleReturn.fromMap).toList();
      final damagedBatches = dmgRows.map(FruitBatch.fromMap).toList();
      final netted = _netVendorItemsAndReturns(rawItems, rawReturns);
      result.add(VendorSettlement.fromMap(
        row,
        items: netted.activeItems,
        returns: netted.postSettlementReturns,
        damagedBatches: damagedBatches,
      ));
    }
    return result;
  }

  // -------------------- REPORTS & ANALYTICS --------------------

  Future<DailyReportSummary> getDailySummary(DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    final startIso = start.toIso8601String();
    final endIso = end.toIso8601String();

    final salesRows = await db.rawQuery('''
      SELECT
        COUNT(*) AS cnt,
        COALESCE(SUM(total_amount), 0) AS total_sales,
        COALESCE(SUM(CASE WHEN payment_mode = 'cash' THEN paid_amount ELSE 0 END), 0) AS cash_sales,
        COALESCE(SUM(CASE WHEN payment_mode = 'bank' THEN paid_amount ELSE 0 END), 0) AS bank_sales,
        COALESCE(SUM(CASE WHEN payment_mode = 'partial' THEN paid_amount ELSE 0 END), 0) AS partial_cash,
        COALESCE(SUM(balance_amount), 0) AS credit_given,
        COALESCE(SUM(commission_total), 0) AS commission_total
      FROM sales
      WHERE created_at >= ? AND created_at < ?
    ''', [startIso, endIso]);

    // Same-day credit settlement rule: if credit given today is settled today,
    // move that amount out of Credit Given and into Cash Sales (without double-counting Cash in Hand).
    final creditByCustRows = await db.rawQuery('''
      SELECT customer_id, COALESCE(SUM(balance_amount), 0) AS given
      FROM sales
      WHERE created_at >= ? AND created_at < ? AND customer_id IS NOT NULL AND balance_amount > 0
      GROUP BY customer_id
    ''', [startIso, endIso]);
    final paidByCustRows = await db.rawQuery('''
      SELECT customer_id, COALESCE(SUM(amount), 0) AS paid
      FROM credit_payments
      WHERE paid_at >= ? AND paid_at < ?
      GROUP BY customer_id
    ''', [startIso, endIso]);
    final givenByCust = <int, double>{
      for (final m in creditByCustRows)
        if (m['customer_id'] != null)
          (m['customer_id'] as num).toInt(): (m['given'] as num).toDouble(),
    };
    double sameDayCreditSettled = 0.0;
    for (final m in paidByCustRows) {
      final cid = (m['customer_id'] as num?)?.toInt();
      if (cid != null && givenByCust.containsKey(cid)) {
        final paid = (m['paid'] as num).toDouble();
        final given = givenByCust[cid]!;
        sameDayCreditSettled += paid < given ? paid : given;
      }
    }

    final creditRows = await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0) AS collected
      FROM credit_payments
      WHERE paid_at >= ? AND paid_at < ?
    ''', [startIso, endIso]);

    final returnRows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(return_amount), 0) AS total_returns,
        COALESCE(SUM(commission_reversed), 0) AS comm_reversed,
        COALESCE(SUM(CASE WHEN refund_mode = 'cash' THEN return_amount ELSE 0 END), 0) AS cash_refunds
      FROM sale_returns
      WHERE created_at >= ? AND created_at < ?
    ''', [startIso, endIso]);

    final laborRows = await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0) AS labor_paid
      FROM labor_payments
      WHERE paid_at >= ? AND paid_at < ?
        AND COALESCE(payment_method, 'cash') = 'cash'
    ''', [startIso, endIso]);

    final r = salesRows.first;
    final ret = returnRows.first;
    final totalReturns = (ret['total_returns'] as num).toDouble();
    final commReversed = (ret['comm_reversed'] as num).toDouble();
    final cashRefunds = (ret['cash_refunds'] as num).toDouble();
    final laborPaid = (laborRows.first['labor_paid'] as num).toDouble();
    final rawCashSales = (r['cash_sales'] as num).toDouble();
    final rawBankSales = (r['bank_sales'] as num).toDouble();
    final rawCreditGiven = (r['credit_given'] as num).toDouble();
    final rawCreditCollected = (creditRows.first['collected'] as num).toDouble();

    return DailyReportSummary(
      date: start,
      totalSales: ((r['total_sales'] as num).toDouble() - totalReturns)
          .clamp(0.0, double.infinity),
      cashSales: rawCashSales + sameDayCreditSettled,
      bankSales: rawBankSales,
      partialCashCollected: (r['partial_cash'] as num).toDouble(),
      creditGiven:
          (rawCreditGiven - sameDayCreditSettled).clamp(0.0, double.infinity),
      creditPaymentsCollected: (rawCreditCollected - sameDayCreditSettled)
          .clamp(0.0, double.infinity),
      totalCommission: ((r['commission_total'] as num).toDouble() - commReversed)
          .clamp(0.0, double.infinity),
      totalReturns: totalReturns,
      cashRefunds: cashRefunds,
      laborPaymentsTotal: laborPaid,
      invoiceCount: (r['cnt'] as num).toInt(),
    );
  }

  Future<List<SaleItem>> getUnsettledSaleItemsForVendor(int vendorId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT si.*, v.name AS vendor_name
      FROM sale_items si
      INNER JOIN fruit_batches fb ON fb.id = si.batch_id
      LEFT JOIN vendors v ON v.id = si.vendor_id
      WHERE si.vendor_id = ?
        AND si.settlement_id IS NULL
        AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
      ORDER BY si.id DESC
    ''', [vendorId]);
    final retRows = await db.rawQuery('''
      SELECT sr.*, v.name AS vendor_name
      FROM sale_returns sr
      INNER JOIN fruit_batches fb ON fb.id = sr.batch_id
      LEFT JOIN vendors v ON v.id = sr.vendor_id
      WHERE sr.vendor_id = ?
        AND sr.settlement_id IS NULL
        AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
    ''', [vendorId]);
    final netted = _netVendorItemsAndReturns(
      rows.map(SaleItem.fromMap).toList(),
      retRows.map(SaleReturn.fromMap).toList(),
    );
    return netted.activeItems.take(30).toList();
  }

  Future<List<Map<String, dynamic>>> getCommissionBreakdownForDate(
      DateTime date) async {
    final db = await database;
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));
    return db.rawQuery('''
      SELECT
        si.batch_code,
        si.fruit_name,
        v.name AS vendor_name,
        SUM(si.weight_kg) AS total_kg,
        SUM(si.line_total) AS gross_sales,
        SUM(si.commission_amount) AS commission_amount,
        SUM(si.vendor_amount) AS vendor_amount
      FROM sale_items si
      INNER JOIN sales s ON s.id = si.sale_id
      INNER JOIN fruit_batches fb ON fb.id = si.batch_id
      INNER JOIN vendors v ON v.id = si.vendor_id
      WHERE s.created_at >= ? AND s.created_at < ?
        AND COALESCE(fb.stock_source, 'vendor') != 'purchased'
      GROUP BY si.batch_id, si.batch_code, si.fruit_name, v.name
      ORDER BY gross_sales DESC
    ''', [start.toIso8601String(), end.toIso8601String()]);
  }

  Future<double> getTotalCustomerOutstanding() async {
    final db = await database;
    final rows = await db.rawQuery(
        'SELECT COALESCE(SUM(outstanding_balance), 0) AS total FROM customers');
    return (rows.first['total'] as num).toDouble();
  }

  // -------------------- JSON BACKUP EXPORT / IMPORT --------------------

  Future<Map<String, dynamic>> exportDatabaseToMap() async {
    final db = await database;
    final tables = [
      'fruit_catalog',
      'vendors',
      'fruit_batches',
      'customers',
      'sales',
      'vendor_settlements',
      'sale_items',
      'sale_returns',
      'credit_payments',
      'old_credit_entries',
      'labor_payments',
      'non_stock_bills',
    ];
    final data = <String, dynamic>{
      'schema_version': _dbVersion,
      'exported_at': DateTime.now().toIso8601String(),
    };
    for (final table in tables) {
      data[table] = await db.query(table);
    }
    return data;
  }

  Future<void> importDatabaseFromMap(Map<String, dynamic> data) async {
    final db = await database;
    final insertOrder = [
      'fruit_catalog',
      'vendors',
      'fruit_batches',
      'customers',
      'sales',
      'vendor_settlements',
      'sale_items',
      'sale_returns',
      'credit_payments',
      'old_credit_entries',
      'labor_payments',
      'non_stock_bills',
    ];
    final deleteOrder = insertOrder.reversed.toList();

    await db.transaction((txn) async {
      for (final table in deleteOrder) {
        await txn.delete(table);
      }
      for (final table in insertOrder) {
        final rows = data[table];
        if (rows is List) {
          final colInfo = await txn.rawQuery('PRAGMA table_info($table)');
          final validCols = colInfo.map((c) => c['name'].toString()).toSet();
          for (final item in rows) {
            if (item is Map) {
              final filtered = <String, dynamic>{};
              for (final entry in item.entries) {
                final k = entry.key.toString();
                if (validCols.contains(k)) {
                  filtered[k] = entry.value;
                }
              }
              if (filtered.isNotEmpty) {
                await txn.insert(table, filtered);
              }
            }
          }
        }
      }
      // If restoring an older backup without fruit_catalog, re-seed default fruits
      final fruitCountRows =
          await txn.rawQuery('SELECT COUNT(*) AS cnt FROM fruit_catalog');
      final fruitCount = (fruitCountRows.first['cnt'] as num?)?.toInt() ?? 0;
      if (fruitCount == 0) {
        final now = DateTime.now().toIso8601String();
        for (final raw in FruitBatch.commonFruitSuggestions) {
          final parsed = FruitCatalogItem.fromMap({
            'name': raw,
            'created_at': now,
          });
          await txn.insert(
            'fruit_catalog',
            {
              'name': parsed.name,
              'name_si': parsed.nameSi,
              'name_en': parsed.nameEn,
              'created_at': now,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }
    });
  }

  /// Clears all shop sales, stock batches, returns, settlements, payments, and
  /// resets customer credit balances to 0 while preserving Vendors, Customers,
  /// Fruit Catalog, Settings, and License. Requires POS License admin approval.
  Future<void> clearShopSalesHistory() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('sale_items');
      await txn.delete('sale_returns');
      await txn.delete('sales');
      await txn.delete('vendor_settlements');
      await txn.delete('credit_payments');
      await txn.delete('old_credit_entries');
      await txn.delete('labor_payments');
      await txn.delete('non_stock_bills');
      await txn.delete('fruit_batches');
      await txn.rawUpdate('UPDATE customers SET outstanding_balance = 0.0');
    });
  }
}
