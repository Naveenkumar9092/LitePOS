import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:billing_pos_app/features/dashboard/models/dashboard_models.dart";
import "package:billing_pos_app/features/dashboard/presentation/dashboard_state.dart";
import "package:billing_pos_app/features/dashboard/presentation/components/sadmin_dashboard_view.dart";
import "package:billing_pos_app/features/dashboard/presentation/components/sadmin_visual_charts.dart";
import "package:billing_pos_app/features/dashboard/presentation/sadmin_monitoring_screen.dart";

void main() {
  group("SAdmin Visual Charts & Dashboard Tests", () {
    testWidgets("SAdminDonutChart renders center text and slice legends", (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SAdminDonutChart(
              centerTitle: "75%",
              centerSubtitle: "Active",
              slices: [
                DonutSlice(label: "Active Users", value: 3, color: Colors.green),
                DonutSlice(label: "Inactive Users", value: 1, color: Colors.amber),
              ],
            ),
          ),
        ),
      );

      expect(find.text("75%"), findsOneWidget);
      expect(find.text("Active"), findsOneWidget);
      expect(find.text("Active Users"), findsOneWidget);
      expect(find.text("3 (75%)"), findsOneWidget);
      expect(find.text("Inactive Users"), findsOneWidget);
      expect(find.text("1 (25%)"), findsOneWidget);
    });

    testWidgets("SAdminRadialGauge renders progress label", (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SAdminRadialGauge(
              progress: 0.9,
              color: Colors.blue,
              label: "90%",
            ),
          ),
        ),
      );

      expect(find.text("90%"), findsOneWidget);
    });

    testWidgets("SAdminDashboardView renders pie charts, gauges, and infrastructure tiles", (tester) async {
      final mockModel = SAdminDashboardModel(
        shop: ShopInfoModel(
          companyId: 1,
          companyName: "LitePOS Retail Enterprises",
          shopId: 1,
          shopName: "LitePOS Main Store",
          businessType: "Cafe",
          currencyCode: "INR",
          contactNumber: "9876543210",
          email: "admin@litepos.com",
        ),
        totalUsers: 4,
        activeUsers: 3,
        registeredDevices: 2,
        offlineDevices: 1,
        syncFailures: 0,
        totalInvoicesAllTime: 25,
        totalSalesAllTime: 12500.0,
        appHealth: AppHealthModel(
          status: "Healthy",
          databaseConnection: "Connected",
          localDbStatus: "Ready",
          pendingSyncRecords: 0,
          serverTimeUtc: "2026-12-08 05:15:00Z",
        ),
        recentAuditActivities: [
          "SAdmin logged in from POS-TERM-01",
          "Admin profile created",
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sadminDashboardProvider.overrideWith((ref) async => mockModel),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SAdminDashboardView(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text("User Accounts Distribution"), findsOneWidget);
      expect(find.text("POS Fleet & Sync Status"), findsOneWidget);
      expect(find.text("Platform Monitoring (Read-Only)"), findsNothing);
      expect(find.text("Cloud Infrastructure Health"), findsOneWidget);
      expect(find.text("Security & Audit Trail"), findsOneWidget);
      expect(find.text("2 Events"), findsOneWidget);
      expect(find.text("Create Admin Profile"), findsOneWidget);
    });

    testWidgets("SAdminMonitoringScreen renders standalone read-only monitoring view", (tester) async {
      final mockModel = SAdminDashboardModel(
        shop: ShopInfoModel(
          companyId: 1,
          companyName: "LitePOS Retail Enterprises",
          shopId: 1,
          shopName: "LitePOS Main Store",
          businessType: "Cafe",
          currencyCode: "INR",
          contactNumber: "9876543210",
          email: "admin@litepos.com",
        ),
        totalUsers: 4,
        activeUsers: 3,
        registeredDevices: 2,
        offlineDevices: 1,
        syncFailures: 0,
        totalInvoicesAllTime: 25,
        totalSalesAllTime: 12500.0,
        appHealth: AppHealthModel(
          status: "Healthy",
          databaseConnection: "Connected",
          localDbStatus: "Ready",
          pendingSyncRecords: 0,
          serverTimeUtc: "2026-12-08 05:15:00Z",
        ),
        recentAuditActivities: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sadminDashboardProvider.overrideWith((ref) async => mockModel),
            sadminMonitoringOverviewProvider.overrideWith((ref) async => null),
            sadminLoginHistoryProvider.overrideWith((ref) async => const []),
            sadminAuditLogsProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(
            home: SAdminMonitoringScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text("Platform Monitoring"), findsOneWidget);
      expect(find.text("READ-ONLY"), findsOneWidget);
      expect(find.text("Platform Monitoring (Read-Only)"), findsOneWidget);
    });
  });
}
