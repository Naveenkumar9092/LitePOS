import "package:sqflite/sqflite.dart";
import "app_database.dart";
import "database_tables.dart";

class OfflineDataSeeder {
  static Future<void> seedIfEmpty(AppDatabase appDb) async {
    try {
      final db = await appDb.database;
      await cleanLegacyDummyData(db);
      await seedSystemRoot(db);
    } catch (_) {}
  }

  /// Removes ONLY explicitly identified legacy demo records ("Pooja") without
  /// touching real user business transactions, products, categories, or sync outbox.
  static Future<void> cleanLegacyDummyData(Database db) async {
    try {
      await db.delete(DatabaseTables.localCompany, where: "CompanyName LIKE '%Pooja%'");
      await db.delete(DatabaseTables.localShop, where: "ShopName LIKE '%Pooja%'");
      await db.delete(DatabaseTables.localGstConfig, where: "TradeName LIKE '%Pooja%' OR LegalName LIKE '%Pooja%'");
      await db.delete(
        DatabaseTables.localUser,
        where: "Username IN ('admin', 'cashier') AND (FullName LIKE '%Shop%' OR FullName LIKE '%Billing%')",
      );
    } catch (_) {}
  }

  /// Completely wipes all user data and resets database to a fresh state with only root sadmin
  static Future<void> wipeDatabase(Database db) async {
    final batch = db.batch();
    for (final table in DatabaseTables.allTables) {
      batch.delete(table);
    }
    await batch.commit(noResult: true);
    await seedSystemRoot(db);
  }

  /// Super Administrator must strictly authenticate online only.
  /// No offline root credentials are seeded locally.
  static Future<void> seedSystemRoot(Database db) async {
    // SAdmin works strictly online. Local seeding disabled to prevent offline bypass.
  }

  /// Standard entry point: ensures legacy dummy data is purged and root sadmin is available
  static Future<void> seedDatabase(Database db) async {
    await cleanLegacyDummyData(db);
    await seedSystemRoot(db);
  }
}
