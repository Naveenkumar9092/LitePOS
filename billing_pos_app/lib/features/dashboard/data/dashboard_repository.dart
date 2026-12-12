import "dart:async";
import "package:sqflite/sqflite.dart";
import "../../../core/constants/api_endpoints.dart";
import "../../../core/database/app_database.dart";
import "../../../core/database/database_tables.dart";
import "../../../core/network/dio_client.dart";
import "../models/dashboard_models.dart";
import "../models/sadmin_monitoring_models.dart";

class DashboardRepository {
  final DioClient _dioClient;
  final AppDatabase _db;

  DashboardRepository(this._dioClient, this._db);

  Future<SAdminDashboardModel> getSAdminDashboard() async {
    // SAdmin works strictly online: fetch directly from server without offline fallback
    try {
      final response = await _dioClient.get(ApiEndpoints.dashboardSAdmin).timeout(const Duration(seconds: 20));
      if (response.success && response.data != null) {
        return SAdminDashboardModel.fromJson(response.data as Map<String, dynamic>);
      } else {
        throw Exception(response.message.isNotEmpty ? response.message : "Failed to retrieve Super Admin dashboard data.");
      }
    } catch (e) {
      if (e is TimeoutException) {
        throw Exception("Server connection timed out. Please check your internet connection and try again.");
      }
      throw Exception("Super Administrator requires an active internet connection. Please connect to the internet.");
    }
  }

  Future<SAdminPlatformMonitoringOverview?> getSAdminMonitoringOverview() async {
    try {
      final response = await _dioClient.get(ApiEndpoints.sadminMonitoringOverview).timeout(const Duration(seconds: 15));
      if (response.success && response.data != null) {
        return SAdminPlatformMonitoringOverview.fromJson(response.data as Map<String, dynamic>);
      }
    } catch (_) {}
    return null;
  }

  Future<List<LoginHistoryItem>> getSAdminLoginHistory({int limit = 25}) async {
    try {
      final response = await _dioClient
          .get(ApiEndpoints.sadminMonitoringLoginHistory, queryParameters: {"limit": limit})
          .timeout(const Duration(seconds: 15));
      if (response.success && response.data != null && response.data is List) {
        return (response.data as List<dynamic>)
            .map((e) => LoginHistoryItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<List<PlatformAuditLogItem>> getSAdminAuditLogs({int limit = 25}) async {
    try {
      final response = await _dioClient
          .get(ApiEndpoints.sadminMonitoringAuditLogs, queryParameters: {"limit": limit})
          .timeout(const Duration(seconds: 15));
      if (response.success && response.data != null && response.data is List) {
        return (response.data as List<dynamic>)
            .map((e) => PlatformAuditLogItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<AdminDashboardModel> getAdminDashboard({DateTime? date}) async {
    // 1. FAST LOCAL-FIRST: Load local store metrics (< 2ms)
    final local = await _getLocalAdminDashboard(date: date);

    // 2. Fetch remote live metrics from server
    try {
      final queryParams = <String, dynamic>{};
      if (date != null) {
        queryParams["date"] = date.toIso8601String();
      }
      final response = await _dioClient.get(
        ApiEndpoints.dashboardAdmin,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );

      if (response.success && response.data != null) {
        final remote = AdminDashboardModel.fromJson(response.data as Map<String, dynamic>);
        final pending = await _getLocalPendingAdminDashboard(date: date);
        return _mergeAdminWithLocal(remote, pending);
      }
    } catch (_) {
      // Offline fallback: Return local SQLite numbers
    }

    return local;
  }

  Future<CashierDashboardModel> getCashierDashboard({int? cashierId, DateTime? date}) async {
    // 1. FAST LOCAL-FIRST: Load local cashier metrics (< 2ms)
    final local = await _getLocalCashierDashboard(cashierId: cashierId, date: date);

    // 2. Fetch remote live metrics from server
    try {
      final queryParams = <String, dynamic>{};
      if (cashierId != null) queryParams["cashierId"] = cashierId;
      if (date != null) queryParams["date"] = date.toIso8601String();
      final response = await _dioClient.get(
        ApiEndpoints.dashboardCashier,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );

      if (response.success && response.data != null) {
        return CashierDashboardModel.fromJson(response.data as Map<String, dynamic>);
      }
    } catch (_) {
      // Offline fallback: Return local SQLite numbers
    }

    return local;
  }

  Future<SalesSummaryModel> getSalesSummary({String period = "today"}) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.salesSummary,
        queryParameters: {"period": period},
      );

      if (response.success && response.data != null) {
        return SalesSummaryModel.fromJson(response.data as Map<String, dynamic>);
      }
    } catch (_) {}

    return SalesSummaryModel(
      totalSales: 0.0,
      totalInvoices: 0,
      averageBillValue: 0.0,
      totalDiscount: 0.0,
      totalTax: 0.0,
      netSales: 0.0,
    );
  }

  Future<PaymentSummaryModel> getPaymentSummary({String period = "today"}) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.paymentSummary,
        queryParameters: {"period": period},
      );

      if (response.success && response.data != null) {
        return PaymentSummaryModel.fromJson(response.data as Map<String, dynamic>);
      }
    } catch (_) {}

    return PaymentSummaryModel(
      cashTotal: 0.0,
      upiTotal: 0.0,
      cardTotal: 0.0,
      otherTotal: 0.0,
      grandTotal: 0.0,
      cashTransactions: 0,
      upiTransactions: 0,
      cardTransactions: 0,
    );
  }

  Future<List<RecentTransactionModel>> getRecentTransactions({int limit = 10, int? cashierId}) async {
    try {
      final queryParams = <String, dynamic>{"limit": limit};
      if (cashierId != null) queryParams["cashierId"] = cashierId;

      final response = await _dioClient.get(
        ApiEndpoints.recentTransactions,
        queryParameters: queryParams,
      );

      if (response.success && response.data != null) {
        final list = response.data as List<dynamic>;
        return list.map((e) => RecentTransactionModel.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {
      return await _getLocalRecentTransactions(limit: limit, cashierId: cashierId);
    }
    return await _getLocalRecentTransactions(limit: limit, cashierId: cashierId);
  }

  // --- Local SQLite Aggregation (Offline-First) ---

  Future<AdminDashboardModel> _getLocalAdminDashboard({DateTime? date}) async {
    try {
      final db = await _db.database;
      final invoiceCount = Sqflite.firstIntValue(
            await db.rawQuery("SELECT COUNT(*) FROM ${DatabaseTables.localInvoice}"),
          ) ??
          0;
      final salesResult = await db.rawQuery(
        "SELECT SUM(GrandTotal) as Total, SUM(TaxAmount) as Tax, SUM(DiscountAmount) as Discount FROM ${DatabaseTables.localInvoice} WHERE InvoiceStatus != 3",
      );
      final totalSales = (salesResult.first["Total"] as num?)?.toDouble() ?? 0.0;
      final totalTax = (salesResult.first["Tax"] as num?)?.toDouble() ?? 0.0;
      final totalDiscount = (salesResult.first["Discount"] as num?)?.toDouble() ?? 0.0;
      final avgBill = invoiceCount > 0 ? totalSales / invoiceCount : 0.0;

      final paymentRows = await db.rawQuery(
        "SELECT PaymentModeName, SUM(Amount) as ModeSum, COUNT(*) as ModeCount FROM ${DatabaseTables.localPayment} GROUP BY PaymentModeName",
      );

      double cash = 0.0;
      double upi = 0.0;
      double card = 0.0;
      int cashCount = 0;
      int upiCount = 0;
      int cardCount = 0;

      for (final r in paymentRows) {
        final mode = (r["PaymentModeName"] as String? ?? "").toLowerCase();
        final amt = (r["ModeSum"] as num?)?.toDouble() ?? 0.0;
        final cnt = (r["ModeCount"] as num?)?.toInt() ?? 0;
        if (mode.contains("cash")) {
          cash += amt;
          cashCount += cnt;
        } else if (mode.contains("upi")) {
          upi += amt;
          upiCount += cnt;
        } else if (mode.contains("card")) {
          card += amt;
          cardCount += cnt;
        }
      }

      final customerCount = Sqflite.firstIntValue(
            await db.rawQuery("SELECT COUNT(*) FROM ${DatabaseTables.localCustomer}"),
          ) ??
          0;

      final recentTx = await _getLocalRecentTransactions(limit: 5);

      // Compute actual hourly and daily buckets from local SQLite invoices (no synthetic ratios)
      final hourlyRows = await db.rawQuery(
        "SELECT substr(InvoiceDateUTC, 12, 2) as Hr, SUM(GrandTotal) as Amt, COUNT(*) as Cnt "
        "FROM ${DatabaseTables.localInvoice} "
        "WHERE InvoiceStatus != 3 AND InvoiceStatus != 4 "
        "GROUP BY Hr ORDER BY Hr ASC",
      );
      final hourlyTrend = hourlyRows.map((r) {
        final hr = (r["Hr"]?.toString() ?? "00").padLeft(2, "0");
        return SalesGraphPointModel(
          label: "$hr:00",
          amount: (r["Amt"] as num?)?.toDouble() ?? 0.0,
          invoiceCount: (r["Cnt"] as num?)?.toInt() ?? 0,
        );
      }).toList();

      final dailyRows = await db.rawQuery(
        "SELECT substr(InvoiceDateUTC, 1, 10) as Day, SUM(GrandTotal) as Amt, COUNT(*) as Cnt "
        "FROM ${DatabaseTables.localInvoice} "
        "WHERE InvoiceStatus != 3 AND InvoiceStatus != 4 "
        "GROUP BY Day ORDER BY Day DESC LIMIT 7",
      );
      final dailyTrend = dailyRows.reversed.map((r) {
        return SalesGraphPointModel(
          label: r["Day"]?.toString() ?? "",
          amount: (r["Amt"] as num?)?.toDouble() ?? 0.0,
          invoiceCount: (r["Cnt"] as num?)?.toInt() ?? 0,
        );
      }).toList();

      return AdminDashboardModel(
        salesSummary: SalesSummaryModel(
          totalSales: totalSales,
          totalInvoices: invoiceCount,
          averageBillValue: avgBill,
          totalDiscount: totalDiscount,
          totalTax: totalTax,
          netSales: totalSales - totalTax,
        ),
        paymentSummary: PaymentSummaryModel(
          cashTotal: cash,
          upiTotal: upi,
          cardTotal: card,
          otherTotal: 0.0,
          grandTotal: cash + upi + card,
          cashTransactions: cashCount,
          upiTransactions: upiCount,
          cardTransactions: cardCount,
        ),
        totalCustomers: customerCount,
        completedOrders: invoiceCount,
        cancelledOrders: 0,
        dailySalesTrend: hourlyTrend,
        monthlySalesTrend: dailyTrend,
        cashierBreakdown: [
          CashierSalesModel(
            cashierId: 1,
            cashierName: "Store Operator",
            invoiceCount: invoiceCount,
            totalSales: totalSales,
            cashCollected: cash,
            upiCollected: upi,
            cardCollected: card,
          ),
        ],
        recentInvoices: recentTx,
      );
    } catch (_) {
      return AdminDashboardModel(
        salesSummary: SalesSummaryModel(
          totalSales: 0.0,
          totalInvoices: 0,
          averageBillValue: 0.0,
          totalDiscount: 0.0,
          totalTax: 0.0,
          netSales: 0.0,
        ),
        paymentSummary: PaymentSummaryModel(
          cashTotal: 0.0,
          upiTotal: 0.0,
          cardTotal: 0.0,
          otherTotal: 0.0,
          grandTotal: 0.0,
          cashTransactions: 0,
          upiTransactions: 0,
          cardTransactions: 0,
        ),
        totalCustomers: 0,
        completedOrders: 0,
        cancelledOrders: 0,
        dailySalesTrend: [],
        monthlySalesTrend: [],
        cashierBreakdown: [],
        recentInvoices: [],
      );
    }
  }

  Future<CashierDashboardModel> _getLocalCashierDashboard({int? cashierId, DateTime? date}) async {
    try {
      final db = await _db.database;
      final invoiceCount = Sqflite.firstIntValue(
            await db.rawQuery("SELECT COUNT(*) FROM ${DatabaseTables.localInvoice}"),
          ) ??
          0;
      final salesResult = await db.rawQuery(
        "SELECT SUM(GrandTotal) as Total FROM ${DatabaseTables.localInvoice} WHERE InvoiceStatus != 3",
      );
      final totalSales = (salesResult.first["Total"] as num?)?.toDouble() ?? 0.0;

      final paymentRows = await db.rawQuery(
        "SELECT PaymentModeName, SUM(Amount) as ModeSum FROM ${DatabaseTables.localPayment} GROUP BY PaymentModeName",
      );

      double cash = 0.0;
      double upi = 0.0;
      double card = 0.0;

      for (final r in paymentRows) {
        final mode = (r["PaymentModeName"] as String? ?? "").toLowerCase();
        final amt = (r["ModeSum"] as num?)?.toDouble() ?? 0.0;
        if (mode.contains("cash")) {
          cash += amt;
        } else if (mode.contains("upi")) {
          upi += amt;
        } else if (mode.contains("card")) {
          card += amt;
        }
      }

      final recentTx = await _getLocalRecentTransactions(limit: 5, cashierId: cashierId);

      return CashierDashboardModel(
        cashierId: cashierId ?? 1,
        cashierName: "Cashier",
        todaySales: totalSales,
        todayInvoices: invoiceCount,
        cashCollected: cash,
        upiCollected: upi,
        cardCollected: card,
        heldBillsCount: 0,
        shiftSummary: ShiftSummaryModel(
          shiftDate: DateTime.now().toLocal().toString().split(" ")[0],
          openingFloat: 1000.0,
          cashCollected: cash,
          cashOnHand: 1000.0 + cash,
          billsIssued: invoiceCount,
        ),
        recentTransactions: recentTx,
      );
    } catch (_) {
      return CashierDashboardModel(
        cashierId: 1,
        cashierName: "Cashier",
        todaySales: 0.0,
        todayInvoices: 0,
        cashCollected: 0.0,
        upiCollected: 0.0,
        cardCollected: 0.0,
        heldBillsCount: 0,
        shiftSummary: ShiftSummaryModel(
          shiftDate: DateTime.now().toLocal().toString().split(" ")[0],
          openingFloat: 1000.0,
          cashCollected: 0.0,
          cashOnHand: 1000.0,
          billsIssued: 0,
        ),
        recentTransactions: [],
      );
    }
  }

  AdminDashboardModel _emptyAdminDashboard() {
    return AdminDashboardModel(
      salesSummary: SalesSummaryModel(
        totalSales: 0.0,
        totalInvoices: 0,
        averageBillValue: 0.0,
        totalDiscount: 0.0,
        totalTax: 0.0,
        netSales: 0.0,
      ),
      paymentSummary: PaymentSummaryModel(
        cashTotal: 0.0,
        upiTotal: 0.0,
        cardTotal: 0.0,
        otherTotal: 0.0,
        grandTotal: 0.0,
        cashTransactions: 0,
        upiTransactions: 0,
        cardTransactions: 0,
      ),
      totalCustomers: 0,
      completedOrders: 0,
      cancelledOrders: 0,
      dailySalesTrend: [],
      monthlySalesTrend: [],
      cashierBreakdown: [],
      recentInvoices: [],
    );
  }

  Future<AdminDashboardModel> _getLocalPendingAdminDashboard({DateTime? date}) async {
    try {
      final db = await _db.database;
      final pendingCount = Sqflite.firstIntValue(
            await db.rawQuery("SELECT COUNT(*) FROM ${DatabaseTables.localInvoice} WHERE SyncStatus = 0 AND InvoiceStatus != 3"),
          ) ??
          0;
      if (pendingCount == 0) {
        return _emptyAdminDashboard();
      }

      final salesResult = await db.rawQuery(
        "SELECT SUM(GrandTotal) as Total, SUM(TaxAmount) as Tax, SUM(DiscountAmount) as Discount FROM ${DatabaseTables.localInvoice} WHERE SyncStatus = 0 AND InvoiceStatus != 3",
      );
      final totalSales = (salesResult.first["Total"] as num?)?.toDouble() ?? 0.0;
      final totalTax = (salesResult.first["Tax"] as num?)?.toDouble() ?? 0.0;
      final totalDiscount = (salesResult.first["Discount"] as num?)?.toDouble() ?? 0.0;
      final avgBill = pendingCount > 0 ? totalSales / pendingCount : 0.0;

      final paymentRows = await db.rawQuery(
        "SELECT p.PaymentModeName, SUM(p.Amount) as ModeSum, COUNT(*) as ModeCount FROM ${DatabaseTables.localPayment} p INNER JOIN ${DatabaseTables.localInvoice} i ON p.InvoiceId = i.InvoiceId WHERE i.SyncStatus = 0 AND i.InvoiceStatus != 3 GROUP BY p.PaymentModeName",
      );

      double cash = 0.0;
      double upi = 0.0;
      double card = 0.0;
      int cashCount = 0;
      int upiCount = 0;
      int cardCount = 0;

      for (final r in paymentRows) {
        final mode = (r["PaymentModeName"] as String? ?? "").toLowerCase();
        final amt = (r["ModeSum"] as num?)?.toDouble() ?? 0.0;
        final cnt = (r["ModeCount"] as num?)?.toInt() ?? 0;
        if (mode.contains("cash")) {
          cash += amt;
          cashCount += cnt;
        } else if (mode.contains("upi")) {
          upi += amt;
          upiCount += cnt;
        } else if (mode.contains("card")) {
          card += amt;
          cardCount += cnt;
        }
      }

      final recentPending = await _getLocalRecentTransactions(limit: 5, pendingOnly: true);

      return AdminDashboardModel(
        salesSummary: SalesSummaryModel(
          totalSales: totalSales,
          totalInvoices: pendingCount,
          averageBillValue: avgBill,
          totalDiscount: totalDiscount,
          totalTax: totalTax,
          netSales: totalSales - totalTax,
        ),
        paymentSummary: PaymentSummaryModel(
          cashTotal: cash,
          upiTotal: upi,
          cardTotal: card,
          otherTotal: 0.0,
          grandTotal: cash + upi + card,
          cashTransactions: cashCount,
          upiTransactions: upiCount,
          cardTransactions: cardCount,
        ),
        totalCustomers: 0,
        completedOrders: pendingCount,
        cancelledOrders: 0,
        dailySalesTrend: [],
        monthlySalesTrend: [],
        cashierBreakdown: [],
        recentInvoices: recentPending,
      );
    } catch (_) {
      return _emptyAdminDashboard();
    }
  }

  AdminDashboardModel _mergeAdminWithLocal(AdminDashboardModel remote, AdminDashboardModel localPending) {
    final extraSales = localPending.salesSummary.totalSales;
    final extraInvoices = localPending.salesSummary.totalInvoices;
    final extraTax = localPending.salesSummary.totalTax;
    final extraDiscount = localPending.salesSummary.totalDiscount;

    if (extraInvoices == 0) return remote;

    final totalSales = remote.salesSummary.totalSales + extraSales;
    final totalInvoices = remote.salesSummary.totalInvoices + extraInvoices;
    final avgBill = totalInvoices > 0 ? totalSales / totalInvoices : 0.0;

    return AdminDashboardModel(
      salesSummary: SalesSummaryModel(
        totalSales: totalSales,
        totalInvoices: totalInvoices,
        averageBillValue: avgBill,
        totalDiscount: remote.salesSummary.totalDiscount + extraDiscount,
        totalTax: remote.salesSummary.totalTax + extraTax,
        netSales: totalSales - (remote.salesSummary.totalTax + extraTax),
      ),
      paymentSummary: PaymentSummaryModel(
        cashTotal: remote.paymentSummary.cashTotal + localPending.paymentSummary.cashTotal,
        upiTotal: remote.paymentSummary.upiTotal + localPending.paymentSummary.upiTotal,
        cardTotal: remote.paymentSummary.cardTotal + localPending.paymentSummary.cardTotal,
        otherTotal: remote.paymentSummary.otherTotal,
        grandTotal: remote.paymentSummary.grandTotal + localPending.paymentSummary.grandTotal,
        cashTransactions: remote.paymentSummary.cashTransactions + localPending.paymentSummary.cashTransactions,
        upiTransactions: remote.paymentSummary.upiTransactions + localPending.paymentSummary.upiTransactions,
        cardTransactions: remote.paymentSummary.cardTransactions + localPending.paymentSummary.cardTransactions,
      ),
      totalCustomers: remote.totalCustomers + localPending.totalCustomers,
      completedOrders: remote.completedOrders + localPending.completedOrders,
      cancelledOrders: remote.cancelledOrders,
      dailySalesTrend: remote.dailySalesTrend,
      monthlySalesTrend: remote.monthlySalesTrend,
      cashierBreakdown: remote.cashierBreakdown,
      recentInvoices: [
        ...localPending.recentInvoices,
        ...remote.recentInvoices,
      ],
    );
  }

  Future<List<RecentTransactionModel>> _getLocalRecentTransactions({
    int limit = 10,
    int? cashierId,
    bool pendingOnly = false,
  }) async {
    try {
      final db = await _db.database;
      final whereClause = pendingOnly ? "SyncStatus = 0 AND InvoiceStatus != 3" : null;
      final rows = await db.query(
        DatabaseTables.localInvoice,
        where: whereClause,
        orderBy: "CreatedAtUTC DESC",
        limit: limit,
      );

      return rows.map((r) {
        return RecentTransactionModel(
          invoiceId: (r["InvoiceId"] as num?)?.toInt() ?? 0,
          invoiceNumber: r["InvoiceNumber"] as String? ?? "INV-LOCAL",
          customerName: "Walk-in Customer",
          cashierName: "Cashier",
          totalAmount: (r["GrandTotal"] as num?)?.toDouble() ?? 0.0,
          paymentMode: "Cash",
          invoiceStatus: "Active",
          createdAt: r["CreatedAtUTC"] as String? ?? "",
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }
}
