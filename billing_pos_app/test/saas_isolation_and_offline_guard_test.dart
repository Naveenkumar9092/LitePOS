import "dart:convert";
import "package:flutter_test/flutter_test.dart";
import "package:billing_pos_app/core/database/app_database.dart";
import "package:billing_pos_app/core/database/database_tables.dart";
import "package:billing_pos_app/core/network/api_response.dart";
import "package:billing_pos_app/core/network/dio_client.dart";
import "package:billing_pos_app/core/network/network_exceptions.dart";
import "package:billing_pos_app/core/storage/storage_service.dart";
import "package:billing_pos_app/features/authentication/data/auth_repository.dart";
import "package:billing_pos_app/features/authentication/models/auth_response_model.dart";
import "package:billing_pos_app/features/authentication/models/user_model.dart";
import "package:billing_pos_app/features/billing/data/billing_repository.dart";
import "package:billing_pos_app/features/billing/models/cart_item_model.dart";
import "package:billing_pos_app/features/hardware/data/hardware_repository.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";
import "package:billing_pos_app/features/hardware/models/printer_model.dart";
import "package:billing_pos_app/features/hardware/models/receipt_design_model.dart";
import "package:billing_pos_app/features/saas/models/saas_models.dart";
import "package:billing_pos_app/features/saas/services/offline_subscription_guard.dart";

class _OfflineDioClient extends DioClient {
  _OfflineDioClient(super.storage);
  @override
  Future<ApiResponse<T>> get<T>(String path, {Map<String, dynamic>? queryParameters, T Function(dynamic)? fromJson}) async =>
      throw NetworkException(message: "Offline", statusCode: null);
  @override
  Future<ApiResponse<T>> post<T>(String path, {dynamic data, Map<String, dynamic>? queryParameters, T Function(dynamic)? fromJson}) async =>
      throw NetworkException(message: "Offline", statusCode: null);
  @override
  Future<ApiResponse<T>> put<T>(String path, {dynamic data, Map<String, dynamic>? queryParameters, T Function(dynamic)? fromJson}) async =>
      throw NetworkException(message: "Offline", statusCode: null);
}

class _MemStorage implements IStorageService {
  final Map<String, String> data = {};
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> delete(String key) async => data.remove(key);
  @override
  Future<void> clear() async => data.clear();
}

void main() {
  group("Phase 6 & 7 Multi-Tenant SaaS Isolation & Offline Guard", () {
    test("Printer configurations and receipt designs are completely isolated per tenant", () async {
      final storage = _MemStorage();

      // Tenant 1 logs in and configures custom 58mm footer
      await storage.write("current_user_json", jsonEncode({"userId": 10, "companyId": 101, "username": "t1_admin", "roleName": "Admin"}));
      final repoT1 = HardwareRepository(_OfflineDioClient(storage), storage);
      final t1Printers = (await repoT1.getPrinters()).data!;
      await repoT1.saveOrUpdatePrinter(
        t1Printers.first.copyWith(
          printerName: "Tenant 101 Thermal",
          paperSize: PrinterPaperSize.mm58,
          receiptDesign: const ReceiptDesignModel(thankYouMessage: "Thanks from Cafe 101"),
        ),
      );

      // Tenant 2 logs in on the same device
      await storage.write("current_user_json", jsonEncode({"userId": 20, "companyId": 202, "username": "t2_admin", "roleName": "Admin"}));
      final repoT2 = HardwareRepository(_OfflineDioClient(storage), storage);
      final t2Design = await repoT2.loadReceiptDesign();
      expect(t2Design.thankYouMessage, isNot("Thanks from Cafe 101"));

      // Save distinct 80mm receipt design for Tenant 2
      await repoT2.saveReceiptDesign(const ReceiptDesignModel(thankYouMessage: "Gelato 202 Loves You"));

      // Tenant 1 logs back in -> retains Tenant 101 design cleanly without seeing Tenant 202 config
      await storage.write("current_user_json", jsonEncode({"userId": 10, "companyId": 101, "username": "t1_admin", "roleName": "Admin"}));
      final repoT1Again = HardwareRepository(_OfflineDioClient(storage), storage);
      expect((await repoT1Again.loadReceiptDesign()).thankYouMessage, "Thanks from Cafe 101");
    });

    test("OfflineSubscriptionGuard blocks expired past-grace and >72h unverified offline billing", () async {
      final storage = _MemStorage();
      final guard = OfflineSubscriptionGuard(storage);
      final baseUtc = DateTime.now().toUtc();

      // Active subscription allows offline checkout right after verification
      await guard.cacheSubscription(TenantSubscriptionModel(
        id: 1,
        companyId: 55,
        companyName: "Active Cafe",
        planId: 1,
        planCode: "PRO",
        planName: "Pro",
        status: 1,
        billingCycle: 2,
        startsAtUtc: baseUtc.subtract(const Duration(days: 10)),
        currentPeriodEndUtc: baseUtc.add(const Duration(days: 20)),
        graceEndsAtUtc: baseUtc.add(const Duration(days: 23)),
        autoRenew: true,
        remainingTrialDays: 0,
        remainingPeriodDays: 20,
        maxCashierUsers: 5,
        currentCashierUsers: 1,
        maxProducts: 500,
        currentProducts: 10,
        enableBilling: true,
        enableReports: true,
        enableGst: true,
        enablePrinterCustomization: true,
        enableOfflinePos: true,
      ));

      final okCheck = await guard.checkOfflineBillingAllowed(55, nowUtc: baseUtc.add(const Duration(hours: 2)));
      expect(okCheck.allowed, isTrue);

      // Exceeding 72h unverified offline grace window must block indefinite offline bypass
      final staleCheck = await guard.checkOfflineBillingAllowed(55, nowUtc: baseUtc.add(const Duration(hours: 73)));
      expect(staleCheck.allowed, isFalse);

      // Expired past grace period must block immediately
      await guard.cacheSubscription(TenantSubscriptionModel(
        id: 2,
        companyId: 56,
        companyName: "Expired Cafe",
        planId: 1,
        planCode: "TRIAL",
        planName: "Trial",
        status: 5,
        billingCycle: 1,
        startsAtUtc: baseUtc.subtract(const Duration(days: 20)),
        currentPeriodEndUtc: baseUtc.subtract(const Duration(days: 6)),
        graceEndsAtUtc: baseUtc.subtract(const Duration(days: 3)),
        autoRenew: false,
        remainingTrialDays: 0,
        remainingPeriodDays: 0,
        maxCashierUsers: 2,
        currentCashierUsers: 1,
        maxProducts: 100,
        currentProducts: 5,
        enableBilling: true,
        enableReports: true,
        enableGst: true,
        enablePrinterCustomization: true,
        enableOfflinePos: true,
      ));
      final expiredCheck = await guard.checkOfflineBillingAllowed(56, nowUtc: baseUtc);
      expect(expiredCheck.allowed, isFalse);
    });

    test("Tenant switching NEVER deletes pending unsynced offline invoices (SyncStatus = 0) and isolates SQLite queries per tenant", () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;

      final db = AppDatabase();
      await db.wipeAllData();
      final storage = _MemStorage();
      final offlineDio = _OfflineDioClient(storage);
      final billingRepo = BillingRepository(offlineDio, db, storage);
      final authRepo = AuthRepository(offlineDio, storage, db);

      final now = DateTime.utc(2026, 12, 12, 15, 0);
      final tenant1User = UserModel(
        id: 11,
        username: "cashier_t1",
        fullName: "Cashier T1",
        roleId: 3,
        roleName: "Cashier",
        companyId: 101,
        shopId: 1001,
        isActive: true,
        createdAtUtc: now,
      );
      final tenant2User = UserModel(
        id: 22,
        username: "cashier_t2",
        fullName: "Cashier T2",
        roleId: 3,
        roleName: "Cashier",
        companyId: 202,
        shopId: 2002,
        isActive: true,
        createdAtUtc: now,
      );

      // 1. Tenant 1 logs in and creates an offline invoice while disconnected (SyncStatus = 0)
      await authRepo.persistAuthenticatedSession(AuthResponseModel(
        accessToken: "tok_t1",
        refreshToken: "ref_t1",
        expiresAtUtc: now.add(const Duration(hours: 1)),
        user: tenant1User,
        permissions: const [],
      ));

      final createdInv = await billingRepo.createInvoice(
        items: [
          CartItemModel(
            productId: 1,
            productName: "Cold Brew",
            unitPrice: 120,
            quantity: 1,
            discountAmount: 0,
            taxPercentage: 5,
          ),
        ],
        paidAmount: 120,
        paymentMode: 1,
      );
      expect(createdInv.companyId, 101);

      // 2. Tenant 1 logs out -> last_active_company_id preserved, then Tenant 2 logs in on same device
      await authRepo.logout();
      await authRepo.persistAuthenticatedSession(AuthResponseModel(
        accessToken: "tok_t2",
        refreshToken: "ref_t2",
        expiresAtUtc: now.add(const Duration(hours: 1)),
        user: tenant2User,
        permissions: const [],
      ));

      // Tenant 2 must NOT see Tenant 1's offline invoices
      final t2Invoices = await billingRepo.getRecentInvoices();
      expect(t2Invoices, isEmpty);

      // Yet Tenant 1's pending unsynchronized invoice (SyncStatus = 0) MUST still be preserved in SQLite!
      final pendingOtherCount = await authRepo.countPendingSyncInvoicesForOtherTenants(202);
      expect(pendingOtherCount, 1);

      final rawDb = await db.database;
      final outboxRows = await rawDb.query(
        DatabaseTables.localSyncOutbox,
        where: "CompanyId = ? AND SyncStatus != 3",
        whereArgs: [101],
      );
      expect(outboxRows.length, 1);

      // 3. Tenant 1 signs back in -> their unsynced offline invoice is recovered cleanly
      await authRepo.logout();
      await authRepo.persistAuthenticatedSession(AuthResponseModel(
        accessToken: "tok_t1_back",
        refreshToken: "ref_t1_back",
        expiresAtUtc: now.add(const Duration(hours: 1)),
        user: tenant1User,
        permissions: const [],
      ));

      final t1InvoicesAfterReturn = await billingRepo.getRecentInvoices();
      expect(t1InvoicesAfterReturn.length, 1);
      expect(t1InvoicesAfterReturn.first.invoiceNumber, createdInv.invoiceNumber);

      await db.close();
    });
  });
}
