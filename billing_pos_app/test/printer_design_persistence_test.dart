import "dart:convert";
import "package:flutter_test/flutter_test.dart";
import "package:billing_pos_app/core/network/api_response.dart";
import "package:billing_pos_app/core/network/dio_client.dart";
import "package:billing_pos_app/core/network/network_exceptions.dart";
import "package:billing_pos_app/core/storage/storage_service.dart";
import "package:billing_pos_app/features/billing/models/billing_invoice_model.dart";
import "package:billing_pos_app/features/billing/services/thermal_receipt_html_builder.dart";
import "package:billing_pos_app/features/hardware/data/hardware_repository.dart";
import "package:billing_pos_app/features/hardware/models/printer_model.dart";
import "package:billing_pos_app/features/hardware/models/receipt_design_model.dart";
import "package:billing_pos_app/features/hardware/services/esc_pos_generator.dart";
import "package:billing_pos_app/features/hardware/services/printer_driver_service.dart";

class InMemoryStorageService implements IStorageService {
  final Map<String, String> _store = {};

  @override
  Future<void> write(String key, String value) async => _store[key] = value;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<void> clear() async => _store.clear();
}

class FakeOfflineDioClient extends DioClient {
  FakeOfflineDioClient(super.storageService);

  @override
  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
  }) async {
    throw NetworkException(message: "Offline in test", statusCode: null);
  }

  @override
  Future<ApiResponse<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
  }) async {
    throw NetworkException(message: "Offline in test", statusCode: null);
  }

  @override
  Future<ApiResponse<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
  }) async {
    throw NetworkException(message: "Offline in test", statusCode: null);
  }
}

class FakeForbiddenDioClient extends DioClient {
  FakeForbiddenDioClient(super.storageService);

  @override
  Future<ApiResponse<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
  }) async {
    throw NetworkException(message: "Forbidden: Admin role required", statusCode: 403);
  }

  @override
  Future<ApiResponse<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
  }) async {
    throw NetworkException(message: "Forbidden: Admin role required", statusCode: 403);
  }
}

class FakeServerDtoDioClient extends DioClient {
  FakeServerDtoDioClient(super.storageService);

  @override
  Future<ApiResponse<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
  }) async {
    return ApiResponse<T>(
      success: true,
      message: "Updated on server",
      data: {
        "id": 1,
        "printerName": "LS (PMN-1.5-EC2518)",
        "connectionType": 3,
        "bluetoothMacAddress": "66:32:35:57:B0:8D",
        "paperSize": 2,
        "characterColumns": 32,
        "isDefault": true,
        "isActive": true,
      } as T,
    );
  }
}

void main() {
  group("Printer Settings & Receipt Design Persistence and Billing Integration", () {
    test("ReceiptDesignModel serializes and round-trips all flags cleanly", () {
      const design = ReceiptDesignModel(
        showListPosLogo: false,
        showShopLogo: true,
        showShopName: true,
        showShopAddress: false,
        showPhoneNumber: true,
        showGstin: false,
        headerAlignment: ReceiptAlignment.left,
        showBillNumber: true,
        showDateTime: true,
        showCashierName: false,
        showCustomerName: true,
        showCustomerMobile: false,
        showSerialNumber: false,
        showItemName: true,
        showQuantity: true,
        showRate: false,
        showAmount: true,
        showSubtotal: true,
        showDiscount: false,
        showTaxableAmount: false,
        showCgst: false,
        showSgst: false,
        showIgst: false,
        showGrandTotal: true,
        showPaymentMode: true,
        showPaidAmount: true,
        showBalanceOrChange: false,
        showUpiQr: false,
        showBarcode: false,
        showInvoiceNumberBelowBarcode: false,
        showThankYouMessage: true,
        thankYouMessage: "See You Soon!",
        footerAlignment: ReceiptAlignment.right,
      );

      final revived = ReceiptDesignModel.fromJson(design.toJson());
      expect(revived.showListPosLogo, false);
      expect(revived.showGstin, false);
      expect(revived.headerAlignment, ReceiptAlignment.left);
      expect(revived.showCashierName, false);
      expect(revived.showBarcode, false);
      expect(revived.thankYouMessage, "See You Soon!");
      expect(revived.footerAlignment, ReceiptAlignment.right);
    });

    test("HardwareRepository updates existing printer without creating duplicates and retains settings across reloads", () async {
      final storage = InMemoryStorageService();
      final repo = HardwareRepository(FakeOfflineDioClient(storage), storage);

      final initial = (await repo.getPrinters()).data!;
      final countBefore = initial.length;

      final updatedPrinter = initial.first.copyWith(
        printerName: "LS (PMN-1.5-EC2518)",
        paperSize: PrinterPaperSize.mm80,
        characterColumns: 48,
        receiptDesign: const ReceiptDesignModel(
          showCashierName: false,
          thankYouMessage: "Custom Footer Line",
        ),
      );

      await repo.saveOrUpdatePrinter(updatedPrinter);
      final afterFirstSave = (await repo.getPrinters()).data!;
      expect(afterFirstSave.length, countBefore);

      // Simulate re-login with fresh repository reading the same persistent storage
      final freshRepoAfterLogin = HardwareRepository(FakeOfflineDioClient(storage), storage);
      final loadedPrinters = (await freshRepoAfterLogin.getPrinters()).data!;
      final loadedDesign = await freshRepoAfterLogin.loadReceiptDesign();

      expect(loadedPrinters.length, countBefore);
      expect(loadedPrinters.first.paperSize, PrinterPaperSize.mm80);
      expect(loadedDesign.showCashierName, false);
      expect(loadedDesign.thankYouMessage, "Custom Footer Line");
    });

    test("ESC/POS and HTML receipt respect hidden design toggles and custom footer", () {
      final now = DateTime.utc(2026, 12, 12, 8, 9);
      final invoice = BillingInvoiceModel(
        invoiceId: 10,
        invoiceGuid: "g-10",
        invoiceNumber: "INV-20261212-0002",
        companyId: 1,
        companyName: "LitePOS",
        shopId: 1,
        shopName: "LitePOS Main Store",
        customerName: "Walk-in",
        cashierId: 1,
        cashierName: "Anupriya",
        deviceId: "POS-01",
        invoiceDateUtc: now,
        subTotal: 169.49,
        discountAmount: 0,
        taxableAmount: 169.49,
        taxAmount: 30.50,
        grandTotal: 199.99,
        paidAmount: 200.0,
        balanceAmount: 0,
        paymentStatus: 2,
        invoiceStatus: 1,
        syncStatus: 1,
        items: [
          BillingInvoiceItemModel(
            invoiceDetailId: 1,
            invoiceId: 10,
            productId: 5,
            productNameSnapshot: "Coffee",
            unitPrice: 169.49,
            quantity: 1,
            lineTotal: 169.49,
          ),
        ],
        payments: [
          BillingPaymentModel(
            paymentId: 1,
            paymentGuid: "p1",
            invoiceId: 10,
            paymentMode: 1,
            paymentModeName: "Cash",
            amount: 200.0,
            paymentStatus: 2,
            createdAtUtc: now,
          ),
        ],
        createdAtUtc: now,
      );

      const customDesign = ReceiptDesignModel(
        showListPosLogo: false,
        showCashierName: false,
        showBarcode: false,
        thankYouMessage: "Thanks From Admin Config",
      );

      final html = ThermalReceiptHtmlBuilder.buildReceiptHtml(
        invoice: invoice,
        printer: const PrinterConfigurationModel(
          id: 1,
          printerName: "LS",
          paperSize: PrinterPaperSize.mm58,
          characterColumns: 32,
          receiptDesign: customDesign,
        ),
        design: customDesign,
      );

      expect(html.contains("Anupriya"), false);
      expect(html.contains('<div class="brand-name">LISTPOS</div>'), false);
      expect(html.contains('<div class="barcode-section">'), false);
      expect(html.contains("Thanks From Admin Config"), true);

      final escBytes = EscPosGenerator.buildInvoiceReceipt(
        config: const PrinterConfigurationModel(
          id: 1,
          printerName: "LS",
          paperSize: PrinterPaperSize.mm58,
          characterColumns: 32,
          receiptDesign: customDesign,
        ),
        design: customDesign,
        shopName: "LitePOS Main Store",
        invoiceNumber: invoice.invoiceNumber,
        cashierName: invoice.cashierName,
        customerName: "",
        customerMobile: "",
        items: const [
          {"productName": "Coffee", "quantity": 1, "unitPrice": 169.49, "lineTotal": 169.49},
        ],
        subTotal: 169.49,
        discountAmount: 0,
        taxableAmount: 169.49,
        taxAmount: 30.50,
        grandTotal: 199.99,
        paymentMode: "Cash",
      );

      final escText = latin1.decode(escBytes, allowInvalid: true);
      expect(escText.contains("Thanks From Admin Config"), true);
      expect(escText.contains("Anupriya"), false);
    });

    test("HardwareRepository surfaces 403 Forbidden instead of faking local save", () async {
      final storage = InMemoryStorageService();
      final repo = HardwareRepository(FakeForbiddenDioClient(storage), storage);

      final createRes = await repo.createPrinter(const PrinterConfigurationModel(id: 0, printerName: "Unauthorized Printer"));
      expect(createRes.success, false);
      expect(createRes.message, anyOf(contains("403"), contains("Forbidden")));

      final updateRes = await repo.updatePrinter(1, const PrinterConfigurationModel(id: 1, printerName: "LS"));
      expect(updateRes.success, false);
    });

    test("HardwareRepository preserves local receiptDesign and printerModel when syncing online server DTO", () async {
      final storage = InMemoryStorageService();
      final repo = HardwareRepository(FakeServerDtoDioClient(storage), storage);

      const customDesign = ReceiptDesignModel(
        showCashierName: false,
        thankYouMessage: "Retained After Server Sync!",
      );
      final updated = const PrinterConfigurationModel(
        id: 1,
        printerName: "LS (PMN-1.5-EC2518)",
        printerModel: "PMN-1.5-EC2518",
        connectionType: PrinterConnectionType.bluetooth,
        bluetoothMacAddress: "66:32:35:57:B0:8D",
        paperSize: PrinterPaperSize.mm58,
        characterColumns: 32,
        printDensity: 3,
        receiptDesign: customDesign,
        isDefault: true,
      );

      final res = await repo.updatePrinter(1, updated);
      expect(res.success, true);
      expect(res.data?.receiptDesign.showCashierName, false);
      expect(res.data?.receiptDesign.thankYouMessage, "Retained After Server Sync!");
      expect(res.data?.printerModel, "PMN-1.5-EC2518");
      expect(res.data?.printDensity, 3);
    });

    test("HardwareRepository safely recovers from corrupted local storage cache", () async {
      final storage = InMemoryStorageService();
      await storage.write("tenant_default_cached_printers_list", "{not valid json!!!");
      await storage.write("tenant_default_receipt_design_config", "broken-json");

      final repo = HardwareRepository(FakeOfflineDioClient(storage), storage);
      final printers = (await repo.getPrinters()).data!;
      final design = await repo.loadReceiptDesign();

      expect(printers.isNotEmpty, true);
      expect(design.showBillNumber, true);
    });

    test("PrinterDriverService.verifyHardwarePrint refuses to fake Bluetooth print success on desktop VM", () async {
      const btConfig = PrinterConfigurationModel(
        id: 1,
        printerName: "LS (PMN-1.5-EC2518)",
        connectionType: PrinterConnectionType.bluetooth,
        bluetoothMacAddress: "66:32:35:57:B0:8D",
        paperSize: PrinterPaperSize.mm58,
      );
      final bytes = EscPosGenerator.buildTestReceipt(btConfig);

      expect(
        () => PrinterDriverService.verifyHardwarePrint(btConfig, bytes),
        throwsA(isA<UnsupportedError>()),
      );
    });
  });
}
