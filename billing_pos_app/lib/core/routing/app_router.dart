import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:go_router/go_router.dart";
import "../../features/authentication/models/user_model.dart";
import "../../features/authentication/presentation/auth_state.dart";
import "../../features/authentication/presentation/login_screen.dart";
import "../../features/billing/presentation/pos_billing_screen.dart";
import "../../features/categories/presentation/category_management_screen.dart";
import "../../features/branches/presentation/branch_management_screen.dart";
import "../../features/company/presentation/company_profile_screen.dart";
import "../../features/company/presentation/company_setup_screen.dart";
import "../../features/dashboard/presentation/dashboard_screen.dart";
import "../../features/dashboard/presentation/sadmin_monitoring_screen.dart";
import "../../features/dashboard/presentation/sadmin_platform_management_screen.dart";
import "../../features/orders/presentation/order_list_screen.dart";
import "../../features/payments/presentation/payment_management_screen.dart";
import "../../features/gst/presentation/gst_management_screen.dart";
import "../../features/products/presentation/product_list_screen.dart";
import "../../features/users/presentation/user_management_screen.dart";
import "../../features/customers/presentation/customer_directory_screen.dart";
import "../../features/reports/presentation/reports_screen.dart";
import "../../features/sync/presentation/sync_management_screen.dart";
import "../../features/hardware/presentation/hardware_settings_screen.dart";
import "../../features/notifications/presentation/notifications_screen.dart";
import "../../shared/widgets/foundation_shell.dart";
import "route_names.dart";

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _shellNavigatorKey = GlobalKey<NavigatorState>();

const Set<String> _sadminAllowedRoutes = {
  RouteNames.sadminDashboard,
  RouteNames.sadminMonitoring,
  RouteNames.sadminPlatform,
  RouteNames.users,
  RouteNames.sync,
  RouteNames.hardware,
  RouteNames.notifications,
  RouteNames.companySetup,
  RouteNames.companyProfile,
};

const Set<String> _adminAllowedRoutes = {
  RouteNames.adminDashboard,
  RouteNames.posBilling,
  RouteNames.orders,
  RouteNames.payments,
  RouteNames.products,
  RouteNames.categories,
  RouteNames.users,
  RouteNames.gstSettings,
  RouteNames.customers,
  RouteNames.reports,
  RouteNames.hardware,
  RouteNames.notifications,
  RouteNames.companyProfile,
  RouteNames.branches,
  RouteNames.sync,
};

const Set<String> _cashierAllowedRoutes = {
  RouteNames.cashierDashboard,
  RouteNames.posBilling,
  RouteNames.orders,
  RouteNames.payments,
  RouteNames.customers,
  RouteNames.reports,
};

String homeRouteForUser(UserModel user) {
  if (user.isSAdmin) return RouteNames.sadminDashboard;
  if (user.isCashier) return RouteNames.posBilling;
  return RouteNames.adminDashboard;
}

/// Pure role-based route guard evaluated by GoRouter and unit tests.
String? routeRedirectForUser(UserModel? user, String matchedLocation) {
  if (user == null) {
    return matchedLocation == RouteNames.login ? null : RouteNames.login;
  }

  final home = homeRouteForUser(user);
  if (matchedLocation == RouteNames.login || matchedLocation == "/") {
    return home;
  }

  if (user.isSAdmin) {
    return _sadminAllowedRoutes.contains(matchedLocation) ? null : home;
  }
  if (user.isCashier) {
    return _cashierAllowedRoutes.contains(matchedLocation) ? null : home;
  }
  if (user.isAdmin) {
    return _adminAllowedRoutes.contains(matchedLocation) ? null : home;
  }
  return RouteNames.login;
}

GoRouter createAppRouter({
  String initialLocation = RouteNames.login,
  ValueListenable<UserModel?>? authListenable,
}) {
  final listenable = authListenable ?? currentAuthUserNotifier;
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: listenable,
    redirect: (context, state) => routeRedirectForUser(
      listenable.value,
      state.matchedLocation,
    ),
    routes: [
      GoRoute(
        path: RouteNames.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RouteNames.posBilling,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PosBillingScreen(),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => FoundationShell(child: child),
        routes: [
          GoRoute(
            path: RouteNames.sadminDashboard,
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.sadminMonitoring,
            builder: (context, state) => const SAdminMonitoringScreen(),
          ),
          GoRoute(
            path: RouteNames.sadminPlatform,
            builder: (context, state) => const SAdminPlatformManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.adminDashboard,
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.cashierDashboard,
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: RouteNames.companySetup,
            builder: (context, state) => const CompanySetupScreen(),
          ),
          GoRoute(
            path: RouteNames.companyProfile,
            builder: (context, state) => const CompanyProfileScreen(),
          ),
          GoRoute(
            path: RouteNames.branches,
            builder: (context, state) => const BranchManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.users,
            builder: (context, state) => const UserManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.orders,
            builder: (context, state) => const OrderListScreen(),
          ),
          GoRoute(
            path: RouteNames.payments,
            builder: (context, state) => const PaymentManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.gstSettings,
            builder: (context, state) => const GstManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.products,
            builder: (context, state) => const ProductListScreen(),
          ),
          GoRoute(
            path: RouteNames.categories,
            builder: (context, state) => const CategoryManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.customers,
            builder: (context, state) => const CustomerDirectoryScreen(),
          ),
          GoRoute(
            path: RouteNames.reports,
            builder: (context, state) => const ReportsScreen(),
          ),
          GoRoute(
            path: RouteNames.sync,
            builder: (context, state) => const SyncManagementScreen(),
          ),
          GoRoute(
            path: RouteNames.hardware,
            builder: (context, state) => const HardwareSettingsScreen(),
          ),
          GoRoute(
            path: RouteNames.notifications,
            builder: (context, state) => const NotificationsScreen(),
          ),
        ],
      ),
    ],
  );
}

final GoRouter appRouter = createAppRouter();
