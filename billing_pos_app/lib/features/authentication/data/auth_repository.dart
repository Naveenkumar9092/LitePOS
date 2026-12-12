import "dart:async";
import "dart:convert";
import "package:sqflite/sqflite.dart";
import "../../../core/constants/api_endpoints.dart";
import "../../../core/constants/app_constants.dart";
import "../../../core/database/app_database.dart";
import "../../../core/database/database_tables.dart";
import "../../../core/network/dio_client.dart";
import "../../../core/network/network_exceptions.dart";
import "../../../core/storage/storage_service.dart";
import "../models/auth_response_model.dart";
import "../models/user_model.dart";

class AuthRepository {
  final DioClient _dioClient;
  final IStorageService _storageService;
  final AppDatabase _db;

  AuthRepository(this._dioClient, this._storageService, this._db);

  Future<AuthResponseModel> login({
    required String username,
    required String password,
    String? deviceId,
    String? deviceName,
    bool forceOffline = false,
  }) async {
    final cleanUsername = username.trim();
    if (cleanUsername.isEmpty) {
      throw Exception("Please enter username.");
    }
    if (password.trim().isEmpty) {
      throw Exception("Please enter password.");
    }

    final isSAdminAttempt = cleanUsername.toLowerCase() == "sadmin" ||
        cleanUsername.toLowerCase() == "superadmin";

    // Strict requirement: All logins must authenticate online with the cloud/backend API.
    // Offline login fallback is strictly disabled for session creation.
    try {
      final response = await _dioClient.post<AuthResponseModel>(
        ApiEndpoints.login,
        data: {
          "username": cleanUsername,
          "password": password,
          "deviceId": deviceId,
          "deviceName": deviceName,
        },
        fromJson: (json) => AuthResponseModel.fromJson(json as Map<String, dynamic>),
      ).timeout(const Duration(seconds: 30));

      if (response.success && response.data != null) {
        final authData = response.data!;
        await persistAuthenticatedSession(authData);
        return authData;
      } else {
        throw Exception(response.message.isNotEmpty ? response.message : "Invalid username or password.");
      }
    } catch (e) {
      if (e is NetworkException) {
        if (e.statusCode != null && e.statusCode! >= 400 && e.statusCode! < 500) {
          throw Exception(e.message);
        } else if (e.statusCode != null && e.statusCode! >= 500) {
          throw Exception("Server Error (${e.statusCode}): ${e.message}");
        }
      }

      final errorStr = e.toString();
      if (errorStr.contains("Invalid username or password") ||
          errorStr.contains("disabled") ||
          errorStr.contains("Unauthorized") ||
          errorStr.contains("locked") ||
          errorStr.contains("credentials")) {
        rethrow;
      }

      if (e is TimeoutException) {
        throw Exception("Server is waking up or connection timed out. Please try signing in again.");
      }

      // Network / Connectivity failure:
      if (isSAdminAttempt) {
        throw Exception("Super Administrator requires an active internet connection to log in.");
      } else {
        throw Exception("An active internet connection is required to log in. Please connect to the internet.");
      }
    }
  }

  /// Checks whether the backend API is online and reachable
  Future<bool> isOnline() async {
    try {
      final res = await _dioClient.get(ApiEndpoints.ping).timeout(const Duration(seconds: 15));
      return res.success;
    } catch (_) {
      return false;
    }
  }

  Future<AuthResponseModel?> refreshToken() async {
    final refreshToken = await _storageService.read(AppConstants.refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) return null;

    final response = await _dioClient.post<AuthResponseModel>(
      ApiEndpoints.refreshToken,
      data: {
        "refreshToken": refreshToken,
      },
      fromJson: (json) => AuthResponseModel.fromJson(json as Map<String, dynamic>),
    );

    if (response.success && response.data != null) {
      final authData = response.data!;
      await _storageService.write(AppConstants.tokenKey, authData.accessToken);
      await _storageService.write(AppConstants.refreshTokenKey, authData.refreshToken);
      await _storageService.write("current_user_json", jsonEncode(authData.user.toJson()));
      return authData;
    }
    return null;
  }

  Future<void> persistAuthenticatedSession(AuthResponseModel authData) async {
    await _storageService.write(AppConstants.tokenKey, authData.accessToken);
    await _storageService.write(AppConstants.refreshTokenKey, authData.refreshToken);
    await _storageService.write("current_user_json", jsonEncode(authData.user.toJson()));
    await _storageService.write("user_role", authData.user.roleName);
    await _cacheUserToSqlite(authData.user);
    await _handleMultiCompanyIsolation(authData.user);
  }

  Future<void> logout() async {
    try {
      final token = await _storageService.read(AppConstants.tokenKey);
      final refreshToken = await _storageService.read(AppConstants.refreshTokenKey);
      if (token != null && !token.startsWith("offline-token") && refreshToken != null) {
        await _dioClient.post(
          ApiEndpoints.logout,
          data: {"refreshToken": refreshToken},
        ).timeout(const Duration(seconds: 2));
      }
    } catch (_) {
      // Offline or network error during logout should still clear local tokens
    } finally {
      await _storageService.delete(AppConstants.tokenKey);
      await _storageService.delete(AppConstants.refreshTokenKey);
      await _storageService.delete("current_user_json");
      await _storageService.delete("user_role");
      // Intentionally preserve last_active_company_id so switching to another tenant on next login wipes prior tenant SQLite caches.
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final response = await _dioClient.post<bool>(
      ApiEndpoints.changePassword,
      data: {
        "currentPassword": currentPassword,
        "newPassword": newPassword,
        "confirmPassword": confirmPassword,
      },
      fromJson: (json) => json as bool? ?? true,
    );
    return response.success;
  }

  Future<bool> forgotPassword(String usernameOrEmail) async {
    final response = await _dioClient.post<bool>(
      ApiEndpoints.forgotPassword,
      data: {
        "usernameOrEmail": usernameOrEmail,
      },
      fromJson: (json) => json as bool? ?? true,
    );
    return response.success;
  }

  Future<UserModel?> getCachedUser() async {
    final userJson = await _storageService.read("current_user_json");
    if (userJson != null && userJson.isNotEmpty) {
      try {
        final map = jsonDecode(userJson) as Map<String, dynamic>;
        return UserModel.fromJson(map);
      } catch (_) {}
    }
    return null;
  }

  Future<void> _cacheUserToSqlite(UserModel user) async {
    try {
      final db = await _db.database;
      await db.insert(
        DatabaseTables.localUser,
        user.toSqlite(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<int> countPendingSyncInvoicesForOtherTenants(int currentCompanyId) async {
    try {
      final db = await _db.database;
      final result = Sqflite.firstIntValue(
        await db.rawQuery(
          "SELECT COUNT(*) FROM ${DatabaseTables.localInvoice} WHERE CompanyId != ? AND SyncStatus = 0 AND InvoiceStatus != 3",
          [currentCompanyId],
        ),
      );
      return result ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _handleMultiCompanyIsolation(UserModel user) async {
    try {
      final lastCompanyIdStr = await _storageService.read("last_active_company_id");
      final currentCompanyId = user.companyId.toString();

      if (lastCompanyIdStr != null && lastCompanyIdStr != currentCompanyId && !user.isSAdmin) {
        // Multi-tenant SQLite switch safety:
        // 1. Wipe catalog / synced-only cache tables belonging to previous tenant.
        // 2. NEVER delete pending unsynchronized offline invoices (SyncStatus = 0) or pending outbox events!
        //    They remain safely isolated under CompanyId != currentCompanyId until the original tenant signs in to sync.
        final db = await _db.database;
        const catalogCacheTables = [
          DatabaseTables.localCompany,
          DatabaseTables.localShop,
          DatabaseTables.localCategory,
          DatabaseTables.localProduct,
          DatabaseTables.localCustomer,
          DatabaseTables.localTax,
          DatabaseTables.localHsnSac,
          DatabaseTables.localGstConfig,
          DatabaseTables.localCreditNote,
        ];
        for (final table in catalogCacheTables) {
          try {
            await db.delete(table);
          } catch (_) {}
        }

        // Remove only already-synced invoices & their child items/payments from previous tenants
        await db.delete(
          DatabaseTables.localInvoiceDetail,
          where: "InvoiceId IN (SELECT InvoiceId FROM ${DatabaseTables.localInvoice} WHERE CompanyId != ? AND SyncStatus = 1)",
          whereArgs: [user.companyId],
        );
        await db.delete(
          DatabaseTables.localPayment,
          where: "InvoiceId IN (SELECT InvoiceId FROM ${DatabaseTables.localInvoice} WHERE CompanyId != ? AND SyncStatus = 1)",
          whereArgs: [user.companyId],
        );
        await db.delete(
          DatabaseTables.localInvoice,
          where: "CompanyId != ? AND SyncStatus = 1",
          whereArgs: [user.companyId],
        );
        await db.delete(
          DatabaseTables.localSyncOutbox,
          where: "CompanyId != ? AND SyncStatus = 3",
          whereArgs: [user.companyId],
        );
      }
      await _storageService.write("last_active_company_id", currentCompanyId);
    } catch (_) {}
  }
}
