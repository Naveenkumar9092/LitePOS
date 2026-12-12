class ApiEndpoints {
  static const String cloudBaseUrl = "https://litepos.onrender.com/api/v1";
  static const String localBaseUrl = "http://localhost:5000/api/v1";
  static const String baseUrl = cloudBaseUrl;

  // Common External Image Upload API
  static const String commonImageUploadUrl = "https://api.pozo.dev/pozo-common-image-api/upload";

  // Health
  static const String health = "/health";
  static const String ping = "/health/ping";

  // Applications, Company & Branch Setup
  static const String applications = "/applications";
  static const String companySetup = "/company/setup";
  static const String companiesAll = "/company/all";
  static const String companyProfile = "/company/profile";
  static const String companyConfiguration = "/company/configuration";
  static const String companyLogo = "/company/logo";
  static const String branches = "/branches";

  // Authentication & Users
  static const String login = "/auth/login";
  static const String refreshToken = "/auth/refresh";
  static const String logout = "/auth/logout";
  static const String changePassword = "/auth/change-password";
  static const String forgotPassword = "/auth/forgot-password";
  static const String users = "/users";
  static const String roles = "/roles";
  static const String permissions = "/permissions";

  // Dashboard
  static const String dashboardSAdmin = "/dashboard/sadmin";
  static const String sadminMonitoringOverview = "/sadmin/monitoring/overview";
  static const String sadminMonitoringLoginHistory = "/sadmin/monitoring/login-history";
  static const String sadminMonitoringAuditLogs = "/sadmin/monitoring/audit-logs";
  static const String dashboardAdmin = "/dashboard/admin";
  static const String dashboardCashier = "/dashboard/cashier";
  static const String salesSummary = "/dashboard/sales-summary";
  static const String paymentSummary = "/dashboard/payment-summary";
  static const String recentTransactions = "/dashboard/recent-transactions";

  // Products & Categories
  static const String products = "/products";
  static const String productSearch = "/products/search";
  static const String productCategoriesDropdown = "/products/categories-dropdown";
  static const String categories = "/categories";
  static const String categoriesSort = "/categories/sort-order";

  // POS Billing & Orders
  static const String billingCreate = "/billing/create";
  static const String invoices = "/billing/invoices";
  static const String holdBill = "/billing/hold";
  static const String heldBills = "/billing/held";
  static const String resumeBill = "/billing/resume";
  static const String cancelBill = "/billing/cancel";
  static const String reprintBill = "/billing/reprint";
  static const String orders = "/orders";

  // Payments
  static const String payments = "/payments";
  static const String splitPayment = "/payments/split";
  static const String refundPayment = "/payments/refund";
  static const String paymentReconciliation = "/payments/reconciliation";
  static const String cashRegisterOpen = "/cash-register/open";
  static const String cashRegisterClose = "/cash-register/close";

  // GST
  static const String gstTaxes = "/gst/taxes";
  static const String gstHsn = "/gst/hsn";
  static const String gstConfig = "/gst/config";
  static const String gstSummary = "/gst/summary";
  static const String creditNotes = "/gst/credit-notes";

  // Customers
  static const String customers = "/customers";
  static const String customerSearch = "/customers/search";

  // Reports
  static const String reportsSummary = "/reports/summary";
  static const String reportsDaily = "/reports/daily";
  static const String reportsProducts = "/reports/products";
  static const String reportsCategories = "/reports/categories";
  static const String reportsCashiers = "/reports/cashiers";
  static const String reportsGst = "/reports/gst";
  static const String reportsHourly = "/reports/hourly";
  static const String reportsPayments = "/reports/payments";
  static const String reportsExportCsv = "/reports/export/csv";
  static const String reportDailySales = "/reports/daily";
  static const String reportMonthlySales = "/reports/daily";
  static const String reportYearlySales = "/reports/daily";
  static const String reportProductSales = "/reports/products";
  static const String reportCategorySales = "/reports/categories";
  static const String reportCashierSales = "/reports/cashiers";

  // Sync
  static const String syncRegisterDevice = "/sync/register-device";
  static const String syncPush = "/sync/push";
  static const String syncPull = "/sync/pull";
  static const String syncStatus = "/sync/status";
  static const String syncHistory = "/sync/history";
  static const String syncRetry = "/sync/retry";

  // Hardware & Printers
  static const String hardwarePrinters = "/hardware/printers";
  static const String hardwareDefaultPrinter = "/hardware/printers/default";
  static const String hardwareTestPrint = "/hardware/test-print";
  static const String hardwareOpenDrawer = "/hardware/open-drawer";
  static const String hardwareReceipt = "/hardware/receipt";

  // Notifications & Settings
  static const String emailInvoice = "/notifications/email/invoice";
  static const String whatsappInvoice = "/notifications/whatsapp/invoice";
  static const String notificationLogs = "/notifications/logs";
  static const String settingsPreferences = "/settings/preferences";
  static const String settingsBackup = "/settings/backup";
  static const String settingsSystemInfo = "/settings/system-info";

  // Multi-Tenant SaaS: Public, Onboarding, Subscriptions, Payments & SAdmin
  static const String publicPlans = "/public/plans";
  static const String publicSendOtp = "/public/send-otp";
  static const String publicRegister = "/public/register";
  static const String publicContact = "/public/contact";
  static const String onboardingChecklist = "/onboarding/checklist";
  static const String subscriptionPlans = "/subscription-plans";
  static const String subscriptionsCurrent = "/subscriptions/current";
  static const String subscriptionsInvoices = "/subscriptions/invoices";
  static const String subscriptionsSelectPlan = "/subscriptions/select-plan";
  static const String subscriptionsAdminTenants = "/subscriptions/admin/tenants";
  static const String subscriptionsAdminRunLifecycle = "/subscriptions/admin/run-lifecycle";
  static const String saasPaymentsCheckout = "/saas-payments/checkout";
  static const String saasPaymentsVerify = "/saas-payments/verify";
  static const String saasPaymentsHistory = "/saas-payments/history";
  static const String saasPaymentsAdminTransactions = "/saas-payments/admin/transactions";
  static const String sadminSaasOverview = "/sadmin/saas/overview";
  static const String sadminCommunicationConfig = "/sadmin/saas/communication-config";
  static const String sadminCommunicationConfigTest = "/sadmin/saas/communication-config/test";
  static const String sadminSupportGrants = "/support-access";
}

