import "dart:typed_data";
import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";
import "package:billing_pos_app/features/authentication/presentation/auth_state.dart";
import "package:billing_pos_app/features/authentication/models/user_model.dart";
import "package:billing_pos_app/features/billing/models/billing_invoice_model.dart";
import "package:billing_pos_app/features/company/data/company_repository.dart";
import "package:billing_pos_app/features/company/models/company_model.dart";
import "package:billing_pos_app/features/hardware/models/discovered_printer_model.dart";
import "package:billing_pos_app/features/hardware/models/printer_model.dart";
import "package:billing_pos_app/features/hardware/models/receipt_design_model.dart";
import "package:billing_pos_app/features/hardware/presentation/hardware_settings_screen.dart";
import "package:billing_pos_app/features/hardware/presentation/hardware_state.dart";
import "package:billing_pos_app/features/hardware/presentation/widgets/live_receipt_preview_panel.dart";

class FakeHardwareNotifier extends StateNotifier<HardwareState> implements HardwareNotifier {
  PrinterConfigurationModel? lastSavedPrinter;
  ReceiptDesignModel? lastSavedDesign;

  FakeHardwareNotifier(super.state);

  @override
  Future<void> loadPrinters() async {}

  @override
  Future<bool> createPrinter(PrinterConfigurationModel config) async => true;

  @override
  Future<bool> updatePrinter(int id, PrinterConfigurationModel config) async => true;

  @override
  Future<bool> deletePrinter(int id) async => true;

  @override
  Future<bool> setDefaultPrinter(int id) async => true;

  @override
  Future<TestPrintResultModel?> testPrint({int? printerId}) async => null;

  @override
  Future<CashDrawerCommandModel?> openCashDrawer() async => null;

  @override
  Future<ReceiptPrintResultModel?> getInvoiceReceipt(int invoiceId, {int? printerId}) async => null;

  @override
  Future<List<DiscoveredPrinterModel>> scanPrinters(PrinterConnectionType type) async => [];

  @override
  Future<bool> directPrintRaw(PrinterConfigurationModel config, Uint8List bytes) async => true;

  @override
  Future<bool> directTestPrint(PrinterConfigurationModel config) async => false;

  @override
  Future<bool> testConnection(PrinterConfigurationModel config) async => false;

  @override
  Future<bool> saveConfiguration({
    required PrinterConfigurationModel printer,
    ReceiptDesignModel? design,
  }) async {
    lastSavedPrinter = printer;
    lastSavedDesign = design;
    state = state.copyWith(
      defaultPrinter: printer.copyWith(receiptDesign: design ?? state.receiptDesign),
      receiptDesign: design ?? state.receiptDesign,
    );
    return true;
  }

  @override
  Future<void> saveReceiptDesign(ReceiptDesignModel design) async {
    lastSavedDesign = design;
    state = state.copyWith(receiptDesign: design);
  }

  @override
  Future<bool> directPrintSampleReceipt({
    required PrinterConfigurationModel config,
    required ReceiptDesignModel design,
    String shopName = "LitePOS Main Store",
    String? shopAddress,
    String? shopContact,
    String? gstin,
    String? upiId,
  }) async =>
      false;

  @override
  Future<bool> directPrintToken({
    required PrinterConfigurationModel config,
    required List<TokenItemModel> items,
    required String orderId,
    required String tokenNumber,
    bool isEstimate = false,
  }) async =>
      true;

  @override
  Future<bool> directPrintInvoice({
    required BillingInvoiceModel invoice,
    PrinterConfigurationModel? printer,
    String? shopName,
    String? cashierName,
    String? upiId,
    bool isIgst = false,
    String? shopAddress,
    String? shopContact,
    String? gstin,
  }) async =>
      true;

  @override
  void clearMessages() {}
}

class FakeAuthNotifier extends StateNotifier<AuthState> implements AuthNotifier {
  FakeAuthNotifier(super.state);

  @override
  Future<void> checkInitialAuth() async {}

  @override
  Future<bool> login(String username, String password, {bool forceOffline = false}) async => true;

  @override
  Future<void> logout() async {}

  @override
  Future<bool> changePassword(String currentPassword, String newPassword, String confirmPassword) async => true;

  @override
  Future<bool> forgotPassword(String usernameOrEmail) async => true;
}

class FakeCompanyRepository implements CompanyRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<CompanyProfileModel> getProfile({int? companyId}) async {
    return CompanyProfileModel(
      companyId: 1,
      companyName: "LitePOS Group",
      businessCategory: BusinessCategory.cafe,
      email: "store@litepos.in",
      mobileNumber: "9876543210",
      gstin: "33ABCDE1234F1Z5",
      isActive: true,
      shop: ShopModel(
        shopId: 1,
        companyId: 1,
        shopName: "LitePOS Main Store",
        addressLine1: "42 MG Road",
        city: "Chennai",
        state: "Tamil Nadu",
        pincode: "600001",
        country: "India",
        contactNumber: "9876543210",
        email: "store@litepos.in",
        timeZone: "Asia/Kolkata",
        currencyCode: "INR",
        isActive: true,
      ),
    );
  }
}

void main() {
  const testPrinter1 = PrinterConfigurationModel(
    id: 1,
    printerName: "LS (PMN-1.5-EC2518)",
    printerModel: "PMN-1.5-EC2518",
    connectionType: PrinterConnectionType.bluetooth,
    bluetoothMacAddress: "66:32:35:57:B0:8D",
    paperSize: PrinterPaperSize.mm58,
    characterColumns: 32,
    autoCutReceipt: true,
    openCashDrawer: false,
    printQrCode: true,
    printCopies: 1,
    isDefault: true,
    isActive: true,
  );

  const testPrinter2 = PrinterConfigurationModel(
    id: 2,
    printerName: "Counter Thermal 80mm",
    connectionType: PrinterConnectionType.network,
    ipAddress: "192.168.1.100",
    port: 9100,
    paperSize: PrinterPaperSize.mm80,
    characterColumns: 48,
    autoCutReceipt: true,
    openCashDrawer: true,
    printQrCode: true,
    printCopies: 1,
    isDefault: false,
    isActive: true,
  );

  final adminUser = UserModel(
    id: 2,
    companyId: 1,
    fullName: "Admin User",
    username: "admin",
    roleId: 2,
    roleName: "Admin",
    isActive: true,
    createdAtUtc: DateTime.utc(2026, 11, 1),
  );

  final cashierUser = UserModel(
    id: 3,
    companyId: 1,
    fullName: "Cashier User",
    username: "cashier",
    roleId: 3,
    roleName: "Cashier",
    isActive: true,
    createdAtUtc: DateTime.utc(2026, 11, 1),
  );

  final sadminUser = UserModel(
    id: 1,
    companyId: 1,
    fullName: "SAdmin User",
    username: "sadmin",
    roleId: 1,
    roleName: "SAdmin",
    isActive: true,
    createdAtUtc: DateTime.utc(2026, 11, 1),
  );

  Widget createWidgetUnderTest({
    required HardwareState hardwareState,
    required UserModel user,
    FakeHardwareNotifier? fakeHw,
    PrinterSettingsSection initialSection = PrinterSettingsSection.configuration,
  }) {
    final notifier = fakeHw ?? FakeHardwareNotifier(hardwareState);
    return ProviderScope(
      overrides: [
        hardwareNotifierProvider.overrideWith((ref) => notifier),
        authNotifierProvider.overrideWith((ref) => FakeAuthNotifier(AuthState(user: user))),
        companyRepositoryProvider.overrideWith((ref) => FakeCompanyRepository()),
      ],
      child: MaterialApp(
        home: HardwareSettingsScreen(initialSection: initialSection),
      ),
    );
  }

  group("Admin-Only Printer Settings & Receipt Design Screen Tests", () {
    testWidgets("Admin sees 3-column configuration, collapsible receipt design, and live preview on wide desktop", (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const state = HardwareState(
        isLoading: false,
        printers: [testPrinter1, testPrinter2],
        defaultPrinter: testPrinter1,
      );

      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: adminUser));
      await tester.pumpAndSettle();

      expect(find.text("Printer Settings"), findsOneWidget);
      expect(find.text("Configure your thermal printer and customize receipt appearance."), findsOneWidget);
      expect(find.text("Printer Information"), findsOneWidget);
      expect(find.text("Paper Configuration"), findsOneWidget);
      expect(find.text("Printing Options"), findsOneWidget);
      expect(find.text("Receipt Design"), findsOneWidget);
      expect(find.text("Header & Branding"), findsOneWidget);
      expect(find.text("Invoice Information"), findsOneWidget);
      expect(find.text("Barcode & Footer"), findsOneWidget);
      expect(find.text("Live Receipt Preview"), findsOneWidget);
      expect(find.text("58mm • 32 Columns"), findsOneWidget);
      expect(find.text("Save Changes"), findsOneWidget);
      expect(find.text("With Customer"), findsOneWidget);
      expect(find.text("Without Customer"), findsOneWidget);
      expect(find.text("GST Bill"), findsOneWidget);
      expect(find.text("Non-GST Bill"), findsOneWidget);
    });

    testWidgets("Admin sees dedicated Test Print diagnostics panel when Test Print section is active", (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const state = HardwareState(
        isLoading: false,
        printers: [testPrinter1],
        defaultPrinter: testPrinter1,
      );

      await tester.pumpWidget(
        createWidgetUnderTest(
          hardwareState: state,
          user: adminUser,
          initialSection: PrinterSettingsSection.testPrint,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Printer Test & Diagnostics"), findsOneWidget);
      expect(find.text("Test Connection"), findsOneWidget);
      expect(find.text("Print Test Receipt"), findsOneWidget);
      expect(find.text("Print Sample Receipt"), findsOneWidget);
    });

    testWidgets("SAdmin and Cashier are blocked from Printer Settings UI", (tester) async {
      const state = HardwareState(
        isLoading: false,
        printers: [testPrinter1],
        defaultPrinter: testPrinter1,
      );

      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: sadminUser));
      await tester.pumpAndSettle();
      expect(find.text("Admin Access Only"), findsOneWidget);
      expect(find.text("Live Receipt Preview"), findsNothing);

      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: cashierUser));
      await tester.pumpAndSettle();
      expect(find.text("Admin Access Only"), findsOneWidget);
      expect(find.text("Save Changes"), findsNothing);
    });

    testWidgets("Switching 58mm to 80mm shows Unsaved changes, updates preview, and Save Changes persists", (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const state = HardwareState(
        isLoading: false,
        printers: [testPrinter1],
        defaultPrinter: testPrinter1,
      );
      final fakeHw = FakeHardwareNotifier(state);

      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: adminUser, fakeHw: fakeHw));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text("80mm (48 Columns • Counter POS)".split(" ").first).last);
      // Tap paper width 80mm card cleanly using its unique subtitle
      await tester.ensureVisible(find.text("48 Columns • Counter POS"));
      await tester.tap(find.text("48 Columns • Counter POS"));
      await tester.pumpAndSettle();

      expect(find.text("Unsaved changes"), findsOneWidget);
      expect(find.text("Reset Changes"), findsOneWidget);
      expect(find.text("80mm • 48 Columns"), findsOneWidget);

      await tester.ensureVisible(find.text("Save Changes"));
      await tester.tap(find.text("Save Changes"));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(fakeHw.lastSavedPrinter?.paperSize, PrinterPaperSize.mm80);
      expect(fakeHw.lastSavedPrinter?.characterColumns, 48);
    });

    testWidgets("Live preview width override shows mismatch indicator and Reset Changes discards edits", (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const state = HardwareState(
        isLoading: false,
        printers: [testPrinter1],
        defaultPrinter: testPrinter1,
      );

      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: adminUser));
      await tester.pumpAndSettle();

      // Active profile is 58mm; tap preview 80mm pill inside LiveReceiptPreviewPanel
      final preview80Btn = find.descendant(
        of: find.byType(LiveReceiptPreviewPanel),
        matching: find.text("80mm"),
      );
      await tester.ensureVisible(preview80Btn);
      await tester.tap(preview80Btn);
      await tester.pumpAndSettle();

      expect(find.text("Previewing 80mm — active printer profile is 58mm."), findsOneWidget);

      // Modify printer width in config and test Reset Changes
      await tester.ensureVisible(find.text("48 Columns • Counter POS"));
      await tester.tap(find.text("48 Columns • Counter POS"));
      await tester.pumpAndSettle();
      expect(find.text("Unsaved changes"), findsOneWidget);

      await tester.ensureVisible(find.text("Reset Changes"));
      await tester.tap(find.text("Reset Changes"));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.text("Unsaved changes"), findsNothing);
      expect(find.text("58mm • 32 Columns"), findsOneWidget);
    });

    testWidgets("Tablet (1024x768) and Mobile (390x844) layouts render with zero overflow", (tester) async {
      const state = HardwareState(
        isLoading: false,
        printers: [testPrinter1],
        defaultPrinter: testPrinter1,
      );

      // Tablet 2-column mode
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: adminUser));
      await tester.pumpAndSettle();
      expect(find.text("Printer Settings"), findsOneWidget);
      expect(find.text("Live Receipt Preview"), findsOneWidget);

      // Mobile single-column mode
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(createWidgetUnderTest(hardwareState: state, user: adminUser));
      await tester.pumpAndSettle();
      expect(find.text("Printer Setup"), findsOneWidget);
      expect(find.text("Live Receipt Preview"), findsOneWidget);
    });
  });
}
