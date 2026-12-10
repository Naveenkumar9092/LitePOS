# Phase 11 – Test Results

**Date:** 2026-12-10

## 1. Backend Automated Tests (`dotnet test --no-restore` in `BillingPOS/`)
- **Total:** 163
- **Passed:** 163
- **Failed:** 0
- **Skipped:** 0
- **Includes:**
  - `Phase1TenantIsolationTests` (4 new tests verifying `CategoryService`, `CustomerService`, `GstService`, and `HardwareService` isolation across companies)
  - `BranchAndTenantIsolationTests`
  - `RbacAuthorizationTests`
  - `SAdminMonitoringTests`
  - `NotificationServiceTests` (verified non-fake unconfigured failure + real temp backup file creation)
  - `DashboardServiceTests` (verified real `CashRegister.OpeningFloat` lookup)
  - `OrderServiceTests`, `PaymentServiceTests`, `GstServiceTests`, `CustomerServiceTests`, `SyncServiceTests`, `HardwareServiceTests`, `CompanyControllerIntegrationTests`

## 2. Flutter Static Analysis (`flutter analyze` in `billing_pos_app/`)
- **Result:** `No issues found!` (0 errors, 0 warnings)

## 3. Flutter Automated Tests (`flutter test` in `billing_pos_app/`)
- **Total:** 205
- **Passed:** 205
- **Failed:** 0
- **Includes:**
  - `phase1_security_guard_test.dart` (unauthenticated, SAdmin, Admin, and Cashier `GoRouter` route-guard verification)
  - `auth_state_test.dart`
  - `pos_billing_widgets_test.dart` (including Split Payment multi-leg checkout test)
  - `sadmin_dashboard_widget_test.dart`, `sadmin_operations_test.dart`, `thermal_receipt_80mm_test.dart`, and all domain/state tests.
