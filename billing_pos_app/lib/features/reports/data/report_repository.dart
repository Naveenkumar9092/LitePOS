import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:billing_pos_app/core/constants/api_endpoints.dart";
import "package:billing_pos_app/core/database/app_database.dart";
import "package:billing_pos_app/core/database/database_tables.dart";
import "package:billing_pos_app/core/network/api_response.dart";
import "package:billing_pos_app/core/network/dio_client.dart";
import "package:billing_pos_app/features/company/data/company_repository.dart";
import "../models/report_models.dart";

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  final db = ref.watch(appDatabaseProvider);
  return ReportRepository(dioClient, db);
});

class ReportRepository {
  final DioClient _dioClient;
  final AppDatabase? _db;

  ReportRepository(this._dioClient, [this._db]);

  Future<SalesReportSummaryModel?> _getOfflineSalesSummary(ReportFilterModel filter) async {
    if (_db == null) return null;
    try {
      final db = await _db.database;
      final rows = await db.rawQuery(
        "SELECT COUNT(*) as Cnt, COALESCE(SUM(SubTotal),0) as SubT, COALESCE(SUM(DiscountAmount),0) as Disc, "
        "COALESCE(SUM(TaxAmount),0) as Tax, COALESCE(SUM(GrandTotal),0) as Grand, COALESCE(SUM(BalanceAmount),0) as Due "
        "FROM ${DatabaseTables.localInvoice} WHERE InvoiceStatus != 3 AND InvoiceStatus != 4",
      );
      if (rows.isEmpty) return null;
      final r = rows.first;
      final subTotal = (r["SubT"] as num?)?.toDouble() ?? 0.0;
      final totalSales = (r["Grand"] as num?)?.toDouble() ?? 0.0;
      final count = (r["Cnt"] as num?)?.toInt() ?? 0;
      final tax = (r["Tax"] as num?)?.toDouble() ?? 0.0;
      final disc = (r["Disc"] as num?)?.toDouble() ?? 0.0;
      final due = (r["Due"] as num?)?.toDouble() ?? 0.0;
      final payRows = await db.rawQuery(
        "SELECT PaymentModeName, COALESCE(SUM(Amount),0) as Amt FROM ${DatabaseTables.localPayment} GROUP BY PaymentModeName",
      );
      double cash = 0, upi = 0, card = 0;
      for (final p in payRows) {
        final mode = (p["PaymentModeName"]?.toString() ?? "").toLowerCase();
        final amt = (p["Amt"] as num?)?.toDouble() ?? 0.0;
        if (mode.contains("cash")) cash += amt;
        if (mode.contains("upi")) upi += amt;
        if (mode.contains("card")) card += amt;
      }
      return SalesReportSummaryModel(
        fromDateUtc: filter.fromDateUtc,
        toDateUtc: filter.toDateUtc,
        totalInvoices: count,
        totalActiveInvoices: count,
        totalCancelledInvoices: 0,
        grossSales: subTotal,
        totalDiscount: disc,
        netSales: totalSales - tax,
        totalTax: tax,
        grandTotalSales: totalSales,
        totalRefunds: 0.0,
        netRevenue: totalSales,
        totalCashCollected: cash,
        totalUpiCollected: upi,
        totalCardCollected: card,
        totalDueOutstanding: due,
        averageOrderValue: count > 0 ? totalSales / count : 0.0,
      );
    } catch (_) {
      return null;
    }
  }

  Future<ApiResponse<SalesReportSummaryModel>> getSalesSummary(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsSummary,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final model = SalesReportSummaryModel.fromJson(response.data as Map<String, dynamic>);
        return ApiResponse<SalesReportSummaryModel>(
          success: true,
          message: response.message,
          data: model,
        );
      }
      return ApiResponse<SalesReportSummaryModel>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      final offline = await _getOfflineSalesSummary(filter);
      if (offline != null) {
        return ApiResponse<SalesReportSummaryModel>(
          success: true,
          message: "Offline Local Data (Pending Server Sync)",
          data: offline,
        );
      }
      return ApiResponse<SalesReportSummaryModel>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<List<DailySalesModel>>> getDailySales(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsDaily,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final list = (response.data as List<dynamic>)
            .map((e) => DailySalesModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResponse<List<DailySalesModel>>(
          success: true,
          message: response.message,
          data: list,
        );
      }
      return ApiResponse<List<DailySalesModel>>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      if (_db != null) {
        try {
          final db = await _db.database;
          final rows = await db.rawQuery(
            "SELECT substr(InvoiceDateUTC, 1, 10) as Day, COUNT(*) as Cnt, "
            "COALESCE(SUM(SubTotal),0) as SubT, COALESCE(SUM(DiscountAmount),0) as Disc, "
            "COALESCE(SUM(TaxAmount),0) as Tax, COALESCE(SUM(GrandTotal),0) as Grand "
            "FROM ${DatabaseTables.localInvoice} WHERE InvoiceStatus != 3 AND InvoiceStatus != 4 "
            "GROUP BY Day ORDER BY Day DESC LIMIT 30",
          );
          final list = rows.map((r) => DailySalesModel(
            date: DateTime.tryParse(r["Day"]?.toString() ?? "") ?? DateTime.now(),
            invoiceCount: (r["Cnt"] as num?)?.toInt() ?? 0,
            grossSales: (r["SubT"] as num?)?.toDouble() ?? 0.0,
            discountAmount: (r["Disc"] as num?)?.toDouble() ?? 0.0,
            taxAmount: (r["Tax"] as num?)?.toDouble() ?? 0.0,
            netSales: (r["Grand"] as num?)?.toDouble() ?? 0.0,
            cashAmount: 0.0,
            upiAmount: 0.0,
            cardAmount: 0.0,
          )).toList();
          return ApiResponse<List<DailySalesModel>>(
            success: true,
            message: "Offline Local Data (Pending Server Sync)",
            data: list,
          );
        } catch (_) {}
      }
      return ApiResponse<List<DailySalesModel>>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<List<ProductSalesReportModel>>> getProductSales(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsProducts,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final list = (response.data as List<dynamic>)
            .map((e) => ProductSalesReportModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResponse<List<ProductSalesReportModel>>(
          success: true,
          message: response.message,
          data: list,
        );
      }
      return ApiResponse<List<ProductSalesReportModel>>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      return ApiResponse<List<ProductSalesReportModel>>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<List<CategorySalesReportModel>>> getCategorySales(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsCategories,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final list = (response.data as List<dynamic>)
            .map((e) => CategorySalesReportModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResponse<List<CategorySalesReportModel>>(
          success: true,
          message: response.message,
          data: list,
        );
      }
      return ApiResponse<List<CategorySalesReportModel>>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      return ApiResponse<List<CategorySalesReportModel>>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<List<CashierPerformanceReportModel>>> getCashierPerformance(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsCashiers,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final list = (response.data as List<dynamic>)
            .map((e) => CashierPerformanceReportModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResponse<List<CashierPerformanceReportModel>>(
          success: true,
          message: response.message,
          data: list,
        );
      }
      return ApiResponse<List<CashierPerformanceReportModel>>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      return ApiResponse<List<CashierPerformanceReportModel>>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<GstSummaryReportModel>> getGstSummary(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsGst,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final model = GstSummaryReportModel.fromJson(response.data as Map<String, dynamic>);
        return ApiResponse<GstSummaryReportModel>(
          success: true,
          message: response.message,
          data: model,
        );
      }
      return ApiResponse<GstSummaryReportModel>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      return ApiResponse<GstSummaryReportModel>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<List<HourlySalesModel>>> getHourlySales(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsHourly,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final list = (response.data as List<dynamic>)
            .map((e) => HourlySalesModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResponse<List<HourlySalesModel>>(
          success: true,
          message: response.message,
          data: list,
        );
      }
      return ApiResponse<List<HourlySalesModel>>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      return ApiResponse<List<HourlySalesModel>>(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<List<PaymentModeBreakdownModel>>> getPaymentBreakdown(ReportFilterModel filter) async {
    try {
      final response = await _dioClient.get(
        ApiEndpoints.reportsPayments,
        queryParameters: filter.toQueryParams(),
      );
      if (response.success && response.data != null) {
        final list = (response.data as List<dynamic>)
            .map((e) => PaymentModeBreakdownModel.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResponse<List<PaymentModeBreakdownModel>>(
          success: true,
          message: response.message,
          data: list,
        );
      }
      return ApiResponse<List<PaymentModeBreakdownModel>>(
        success: false,
        message: response.message,
      );
    } catch (e) {
      if (_db != null) {
        try {
          final db = await _db.database;
          final rows = await db.rawQuery(
            "SELECT PaymentModeName, COUNT(*) as Cnt, COALESCE(SUM(Amount),0) as Amt "
            "FROM ${DatabaseTables.localPayment} GROUP BY PaymentModeName",
          );
          final grand = rows.fold<double>(0.0, (s, r) => s + ((r["Amt"] as num?)?.toDouble() ?? 0.0));
          final list = rows.map((r) {
            final amt = (r["Amt"] as num?)?.toDouble() ?? 0.0;
            return PaymentModeBreakdownModel(
              paymentMode: r["PaymentModeName"]?.toString() ?? "Cash",
              transactionCount: (r["Cnt"] as num?)?.toInt() ?? 0,
              totalAmount: amt,
              percentage: grand > 0 ? (amt / grand) * 100.0 : 0.0,
            );
          }).toList();
          return ApiResponse<List<PaymentModeBreakdownModel>>(
            success: true,
            message: "Offline Local Data (Pending Server Sync)",
            data: list,
          );
        } catch (_) {}
      }
      return ApiResponse<List<PaymentModeBreakdownModel>>(
        success: false,
        message: e.toString(),
      );
    }
  }
}

