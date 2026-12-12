import "package:flutter_test/flutter_test.dart";
import "package:billing_pos_app/core/routing/app_router.dart";
import "package:billing_pos_app/core/routing/route_names.dart";
import "package:billing_pos_app/features/authentication/models/user_model.dart";

void main() {
  group("Phase 1 Security – GoRouter Role Route Guards", () {
    final now = DateTime.utc(2026, 12, 10);
    final sadmin = UserModel(
      id: 1,
      username: "sadmin",
      fullName: "Super Admin",
      roleId: 1,
      roleName: "SAdmin",
      companyId: 1,
      isActive: true,
      createdAtUtc: now,
    );

    final admin = UserModel(
      id: 2,
      username: "admin1",
      fullName: "Company Admin",
      roleId: 2,
      roleName: "Admin",
      companyId: 10,
      shopId: 100,
      isActive: true,
      createdAtUtc: now,
    );

    final cashier = UserModel(
      id: 3,
      username: "cashier1",
      fullName: "Branch Cashier",
      roleId: 3,
      roleName: "Cashier",
      companyId: 10,
      shopId: 100,
      isActive: true,
      createdAtUtc: now,
    );

    test("Unauthenticated user is redirected to login from protected routes", () {
      expect(routeRedirectForUser(null, RouteNames.login), isNull);
      expect(routeRedirectForUser(null, RouteNames.landing), isNull);
      expect(routeRedirectForUser(null, RouteNames.pricing), isNull);
      expect(routeRedirectForUser(null, RouteNames.register), isNull);
      expect(routeRedirectForUser(null, RouteNames.posBilling), RouteNames.login);
      expect(routeRedirectForUser(null, RouteNames.sadminDashboard), RouteNames.login);
      expect(routeRedirectForUser(null, RouteNames.sadminMonitoring), RouteNames.login);
      expect(routeRedirectForUser(null, RouteNames.users), RouteNames.login);
    });

    test("SAdmin can access platform routes and is blocked from billing/shop routes", () {
      expect(routeRedirectForUser(sadmin, RouteNames.sadminDashboard), isNull);
      expect(routeRedirectForUser(sadmin, RouteNames.sadminMonitoring), isNull);
      expect(routeRedirectForUser(sadmin, RouteNames.sadminPlatform), isNull);
      expect(routeRedirectForUser(sadmin, RouteNames.sadminSaas), isNull);
      expect(routeRedirectForUser(sadmin, RouteNames.subscriptionBilling), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.users), isNull);

      expect(routeRedirectForUser(sadmin, RouteNames.posBilling), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.orders), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.payments), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.reports), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.adminDashboard), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.hardware), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.printerSettings), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.printerConfiguration), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.receiptDesign), RouteNames.sadminDashboard);
      expect(routeRedirectForUser(sadmin, RouteNames.printerTestPrint), RouteNames.sadminDashboard);
    });

    test("Admin can access company routes and is blocked from SAdmin and legacy multi-branch routes", () {
      expect(routeRedirectForUser(admin, RouteNames.adminDashboard), isNull);
      expect(routeRedirectForUser(admin, RouteNames.branches), RouteNames.adminDashboard);
      expect(routeRedirectForUser(admin, RouteNames.posBilling), isNull);
      expect(routeRedirectForUser(admin, RouteNames.users), isNull);
      expect(routeRedirectForUser(admin, RouteNames.gstSettings), isNull);
      expect(routeRedirectForUser(admin, RouteNames.hardware), isNull);
      expect(routeRedirectForUser(admin, RouteNames.printerSettings), isNull);
      expect(routeRedirectForUser(admin, RouteNames.printerConfiguration), isNull);
      expect(routeRedirectForUser(admin, RouteNames.receiptDesign), isNull);
      expect(routeRedirectForUser(admin, RouteNames.printerTestPrint), isNull);
      expect(routeRedirectForUser(admin, RouteNames.subscriptionBilling), isNull);
      expect(routeRedirectForUser(admin, RouteNames.onboarding), isNull);

      expect(routeRedirectForUser(admin, RouteNames.sadminDashboard), RouteNames.adminDashboard);
      expect(routeRedirectForUser(admin, RouteNames.sadminMonitoring), RouteNames.adminDashboard);
      expect(routeRedirectForUser(admin, RouteNames.sadminPlatform), RouteNames.adminDashboard);
      expect(routeRedirectForUser(admin, RouteNames.sadminSaas), RouteNames.adminDashboard);
      expect(routeRedirectForUser(admin, RouteNames.companySetup), RouteNames.adminDashboard);
    });

    test("Cashier can access POS/branch routes and is blocked from Admin/SAdmin routes", () {
      expect(routeRedirectForUser(cashier, RouteNames.posBilling), isNull);
      expect(routeRedirectForUser(cashier, RouteNames.orders), isNull);
      expect(routeRedirectForUser(cashier, RouteNames.payments), isNull);
      expect(routeRedirectForUser(cashier, RouteNames.reports), isNull);

      expect(routeRedirectForUser(cashier, RouteNames.sadminDashboard), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.sadminMonitoring), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.sadminPlatform), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.sadminSaas), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.subscriptionBilling), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.branches), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.adminDashboard), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.users), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.gstSettings), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.products), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.hardware), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.printerSettings), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.printerConfiguration), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.receiptDesign), RouteNames.posBilling);
      expect(routeRedirectForUser(cashier, RouteNames.printerTestPrint), RouteNames.posBilling);
    });
  });
}
