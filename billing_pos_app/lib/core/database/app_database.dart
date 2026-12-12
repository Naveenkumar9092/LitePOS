import "package:flutter/foundation.dart";
import "package:path/path.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";
import "package:sqflite_common_ffi_web/sqflite_ffi_web.dart";
import "database_tables.dart";
import "offline_data_seeder.dart";

class AppDatabase {
  static const String _databaseName = "litepos_local.db";
  static const int _databaseVersion = 2;

  Database? _database;
  Future<Database>? _initFuture;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _initFuture ??= _initDatabase();
    try {
      _database = await _initFuture;
      return _database!;
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  Future<Database> _initDatabase() async {
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWebNoWebWorker;
      try {
        return await databaseFactoryFfiWebNoWebWorker
            .openDatabase(
              _databaseName,
              options: OpenDatabaseOptions(
                version: _databaseVersion,
                onCreate: _onCreate,
                onUpgrade: _onUpgrade,
              ),
            )
            .timeout(
              const Duration(milliseconds: 1500),
              onTimeout: () => databaseFactoryFfiWebNoWebWorker.openDatabase(
                inMemoryDatabasePath,
                options: OpenDatabaseOptions(
                  version: _databaseVersion,
                  onCreate: _onCreate,
                  onUpgrade: _onUpgrade,
                ),
              ),
            );
      } catch (_) {
        return await databaseFactoryFfiWebNoWebWorker.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: _databaseVersion,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
          ),
        );
      }
    }

    if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _databaseName);

    final db = await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await _ensureTenantColumns(db);
    return db;
  }

  Future<void> _ensureTenantColumns(Database db) async {
    const tables = [
      DatabaseTables.localUser,
      DatabaseTables.localCategory,
      DatabaseTables.localCustomer,
      DatabaseTables.localOrder,
      DatabaseTables.localPayment,
      DatabaseTables.localSyncOutbox,
    ];
    for (final table in tables) {
      try {
        await db.execute("ALTER TABLE $table ADD COLUMN CompanyId INTEGER NOT NULL DEFAULT 1");
      } catch (_) {}
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute(DatabaseTables.createCompanyTable);
    batch.execute(DatabaseTables.createShopTable);
    batch.execute(DatabaseTables.createUserTable);
    batch.execute(DatabaseTables.createCategoryTable);
    batch.execute(DatabaseTables.createProductTable);
    batch.execute(DatabaseTables.createCustomerTable);
    batch.execute(DatabaseTables.createOrderTable);
    batch.execute(DatabaseTables.createOrderDetailTable);
    batch.execute(DatabaseTables.createInvoiceTable);
    batch.execute(DatabaseTables.createInvoiceDetailTable);
    batch.execute(DatabaseTables.createPaymentTable);
    batch.execute(DatabaseTables.createTaxTable);
    batch.execute(DatabaseTables.createHsnSacTable);
    batch.execute(DatabaseTables.createGstConfigTable);
    batch.execute(DatabaseTables.createCreditNoteTable);
    batch.execute(DatabaseTables.createSyncOutboxTable);
    batch.execute(DatabaseTables.createSyncLogTable);
    batch.execute(DatabaseTables.createDeviceStateTable);

    await batch.commit(noResult: true);
    await OfflineDataSeeder.seedDatabase(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _ensureTenantColumns(db);
    }
  }

  Future<void> wipeAllData() async {
    final db = await database;
    await OfflineDataSeeder.wipeDatabase(db);
  }

  Future<T> runInTransaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return await db.transaction(action);
  }

  Future<void> close() async {
    _initFuture = null;
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }
}

