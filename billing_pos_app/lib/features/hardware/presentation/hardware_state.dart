import "dart:typed_data";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "../../billing/models/billing_invoice_model.dart";
import "../../company/data/company_repository.dart";
import "../../company/models/company_model.dart";
import "../data/hardware_repository.dart";
import "../models/discovered_printer_model.dart";
import "../models/printer_model.dart";
import "../models/receipt_design_model.dart";
import "../services/esc_pos_generator.dart";
import "../services/printer_driver_service.dart";

class HardwareState {
  final bool isLoading;
  final bool isPrinting;
  final bool isScanning;
  final List<PrinterConfigurationModel> printers;
  final List<DiscoveredPrinterModel> discoveredPrinters;
  final PrinterConfigurationModel? defaultPrinter;
  final ReceiptDesignModel receiptDesign;
  final CompanyProfileModel? companyProfile;
  final bool? isPrinterOnline;
  final String? printerStatusMessage;
  final TestPrintResultModel? lastTestPrint;
  final CashDrawerCommandModel? lastDrawerCommand;
  final ReceiptPrintResultModel? lastReceiptResult;
  final String? errorMessage;
  final String? successMessage;

  const HardwareState({
    this.isLoading = false,
    this.isPrinting = false,
    this.isScanning = false,
    this.printers = const [],
    this.discoveredPrinters = const [],
    this.defaultPrinter,
    this.receiptDesign = const ReceiptDesignModel(),
    this.companyProfile,
    this.isPrinterOnline,
    this.printerStatusMessage,
    this.lastTestPrint,
    this.lastDrawerCommand,
    this.lastReceiptResult,
    this.errorMessage,
    this.successMessage,
  });

  HardwareState copyWith({
    bool? isLoading,
    bool? isPrinting,
    bool? isScanning,
    List<PrinterConfigurationModel>? printers,
    List<DiscoveredPrinterModel>? discoveredPrinters,
    PrinterConfigurationModel? defaultPrinter,
    ReceiptDesignModel? receiptDesign,
    CompanyProfileModel? companyProfile,
    bool? isPrinterOnline,
    String? printerStatusMessage,
    TestPrintResultModel? lastTestPrint,
    CashDrawerCommandModel? lastDrawerCommand,
    ReceiptPrintResultModel? lastReceiptResult,
    String? errorMessage,
    String? successMessage,
    bool clearDefaultPrinter = false,
  }) {
    return HardwareState(
      isLoading: isLoading ?? this.isLoading,
      isPrinting: isPrinting ?? this.isPrinting,
      isScanning: isScanning ?? this.isScanning,
      printers: printers ?? this.printers,
      discoveredPrinters: discoveredPrinters ?? this.discoveredPrinters,
      defaultPrinter: clearDefaultPrinter ? null : (defaultPrinter ?? this.defaultPrinter),
      receiptDesign: receiptDesign ?? this.receiptDesign,
      companyProfile: companyProfile ?? this.companyProfile,
      isPrinterOnline: isPrinterOnline ?? this.isPrinterOnline,
      printerStatusMessage: printerStatusMessage ?? this.printerStatusMessage,
      lastTestPrint: lastTestPrint ?? this.lastTestPrint,
      lastDrawerCommand: lastDrawerCommand ?? this.lastDrawerCommand,
      lastReceiptResult: lastReceiptResult ?? this.lastReceiptResult,
      errorMessage: errorMessage,
      successMessage: successMessage,
    );
  }
}

final hardwareNotifierProvider = StateNotifierProvider<HardwareNotifier, HardwareState>((ref) {
  final repository = ref.watch(hardwareRepositoryProvider);
  final companyRepo = ref.watch(companyRepositoryProvider);
  return HardwareNotifier(repository, companyRepo);
});

class HardwareNotifier extends StateNotifier<HardwareState> {
  final HardwareRepository _repository;
  final CompanyRepository? _companyRepository;

  HardwareNotifier(this._repository, [this._companyRepository]) : super(const HardwareState()) {
    loadPrinters();
  }

  Future<void> loadPrinters() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repository.getPrinters();
      final design = await _repository.loadReceiptDesign();
      CompanyProfileModel? cachedCompany = state.companyProfile;
      try {
        cachedCompany ??= await _companyRepository?.getLocalProfile();
      } catch (_) {}
      if (res.success && res.data != null) {
        final printers = res.data!;
        PrinterConfigurationModel? defaultP;
        for (final p in printers) {
          if (p.isDefault) {
            defaultP = p;
            break;
          }
        }
        defaultP ??= printers.isNotEmpty ? printers.first : null;

        state = state.copyWith(
          isLoading: false,
          printers: printers,
          defaultPrinter: defaultP,
          receiptDesign: defaultP?.receiptDesign ?? design,
          companyProfile: cachedCompany,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to load thermal printers.",
        );
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<bool> createPrinter(PrinterConfigurationModel config) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repository.createPrinter(config);
      if (res.success && res.data != null) {
        await loadPrinters();
        state = state.copyWith(
          successMessage: "Printer '${res.data!.printerName}' added successfully.",
        );
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to add printer.",
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> updatePrinter(int id, PrinterConfigurationModel config) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repository.updatePrinter(id, config);
      if (res.success && res.data != null) {
        await loadPrinters();
        state = state.copyWith(
          successMessage: "Printer '${res.data!.printerName}' updated successfully.",
        );
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to update printer.",
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> deletePrinter(int id) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repository.deletePrinter(id);
      if (res.success) {
        await loadPrinters();
        state = state.copyWith(
          successMessage: "Printer deleted successfully.",
        );
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to delete printer.",
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> setDefaultPrinter(int id) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repository.setDefaultPrinter(id);
      if (res.success && res.data != null) {
        await loadPrinters();
        state = state.copyWith(
          successMessage: "'${res.data!.printerName}' set as default printer.",
        );
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to set default printer.",
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<TestPrintResultModel?> testPrint({int? printerId}) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final res = await _repository.generateTestPrint(printerId: printerId);
      if (res.success && res.data != null) {
        state = state.copyWith(
          isPrinting: false,
          lastTestPrint: res.data,
          successMessage: "Test print generated (${res.data!.byteCount} bytes).",
        );
        return res.data;
      } else {
        state = state.copyWith(
          isPrinting: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to generate test print.",
        );
        return null;
      }
    } catch (e) {
      state = state.copyWith(
        isPrinting: false,
        errorMessage: e.toString(),
      );
      return null;
    }
  }

  Future<CashDrawerCommandModel?> openCashDrawer() async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final res = await _repository.openCashDrawer();
      if (res.success && res.data != null) {
        state = state.copyWith(
          isPrinting: false,
          lastDrawerCommand: res.data,
          successMessage: "Cash drawer kick pulse generated (${res.data!.hexString}).",
        );
        return res.data;
      } else {
        state = state.copyWith(
          isPrinting: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to trigger cash drawer.",
        );
        return null;
      }
    } catch (e) {
      state = state.copyWith(
        isPrinting: false,
        errorMessage: e.toString(),
      );
      return null;
    }
  }

  Future<ReceiptPrintResultModel?> getInvoiceReceipt(int invoiceId, {int? printerId}) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final res = await _repository.getInvoiceReceipt(invoiceId, printerId: printerId);
      if (res.success && res.data != null) {
        state = state.copyWith(
          isPrinting: false,
          lastReceiptResult: res.data,
          successMessage: "Receipt for Invoice #${res.data!.invoiceNumber} generated.",
        );
        return res.data;
      } else {
        state = state.copyWith(
          isPrinting: false,
          errorMessage: res.message.isNotEmpty ? res.message : "Failed to generate invoice receipt.",
        );
        return null;
      }
    } catch (e) {
      state = state.copyWith(
        isPrinting: false,
        errorMessage: e.toString(),
      );
      return null;
    }
  }

  // ─── NEW SCANNING & DIRECT HARDWARE PRINTING ──────────────────────

  /// Scans for available Bluetooth, USB, or Network printers.
  Future<List<DiscoveredPrinterModel>> scanPrinters(PrinterConnectionType type) async {
    state = state.copyWith(isScanning: true, errorMessage: null);
    try {
      final devices = await PrinterDriverService.scanPrinters(type);
      state = state.copyWith(
        isScanning: false,
        discoveredPrinters: devices,
        successMessage: "Discovered ${devices.length} ${type.name} printer(s).",
      );
      return devices;
    } catch (e) {
      state = state.copyWith(
        isScanning: false,
        errorMessage: "Scan failed: $e",
      );
      return [];
    }
  }

  /// Sends raw ESC/POS bytes directly to the specified printer hardware.
  Future<bool> directPrintRaw(PrinterConfigurationModel config, Uint8List bytes) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final success = await PrinterDriverService.printRawBytes(config, bytes);
      state = state.copyWith(
        isPrinting: false,
        successMessage: success ? "Printed successfully on '${config.printerName}'" : null,
        errorMessage: success ? null : "Printing failed on '${config.printerName}'",
      );
      return success;
    } catch (e) {
      state = state.copyWith(
        isPrinting: false,
        errorMessage: "Print error: $e",
      );
      return false;
    }
  }

  /// Generates and immediately transmits a test print receipt to physical printer hardware.
  /// Strictly requires hardware confirmation before reporting success.
  Future<bool> directTestPrint(PrinterConfigurationModel config) async {
    final bytes = EscPosGenerator.buildTestReceipt(config);
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final ok = await PrinterDriverService.verifyHardwarePrint(config, bytes);
      state = state.copyWith(
        isPrinting: false,
        isPrinterOnline: ok,
        printerStatusMessage: ok
            ? "Test receipt printed on '${config.printerName}'"
            : "Printer '${config.printerName}' did not confirm test print.",
        successMessage: ok ? "Test Print completed on '${config.printerName}'." : null,
        errorMessage: ok ? null : "Test Print could not be confirmed by '${config.printerName}'.",
      );
      return ok;
    } catch (e) {
      state = state.copyWith(
        isPrinting: false,
        isPrinterOnline: false,
        printerStatusMessage: e.toString(),
        errorMessage: "Test Print failed: $e",
      );
      return false;
    }
  }

  /// Checks live connection status of the target printer.
  Future<bool> testConnection(PrinterConfigurationModel config) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final probe = await PrinterDriverService.probeConnection(config);
    state = state.copyWith(
      isLoading: false,
      isPrinterOnline: probe.connected,
      printerStatusMessage: probe.message,
      successMessage: probe.connected ? probe.message : null,
      errorMessage: probe.connected ? null : probe.message,
    );
    return probe.connected;
  }

  /// Saves Printer Configuration + Receipt Design without creating duplicates.
  Future<bool> saveConfiguration({
    required PrinterConfigurationModel printer,
    ReceiptDesignModel? design,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final effectiveDesign = design ?? state.receiptDesign;
      final syncedPrinter = printer.copyWith(
        receiptDesign: effectiveDesign,
        printLogo: effectiveDesign.showShopLogo,
        printQrCode: effectiveDesign.showUpiQr,
        footerCustomText: effectiveDesign.thankYouMessage,
      );
      final res = await _repository.saveOrUpdatePrinter(syncedPrinter);
      if (res.success && res.data != null) {
        state = state.copyWith(
          receiptDesign: effectiveDesign,
          defaultPrinter: res.data,
          successMessage: "Printer & receipt design configuration saved.",
        );
        await loadPrinters();
        return true;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: res.message.isNotEmpty ? res.message : "Failed to save configuration.",
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<void> saveReceiptDesign(ReceiptDesignModel design) async {
    await _repository.saveReceiptDesign(design);
    state = state.copyWith(
      receiptDesign: design,
      defaultPrinter: state.defaultPrinter?.copyWith(receiptDesign: design),
    );
  }

  /// Sends a realistic sample invoice using the selected printer & receipt design.
  Future<bool> directPrintSampleReceipt({
    required PrinterConfigurationModel config,
    required ReceiptDesignModel design,
    String shopName = "LitePOS Main Store",
    String? shopAddress,
    String? shopContact,
    String? gstin,
    String? upiId,
  }) async {
    final effectiveConfig = config.copyWith(receiptDesign: design);
    final bytes = EscPosGenerator.buildInvoiceReceipt(
      config: effectiveConfig,
      design: design,
      shopName: shopName,
      shopAddress: shopAddress,
      shopContact: shopContact,
      gstin: gstin,
      invoiceNumber: "INV-20261212-0002",
      cashierName: "Admin",
      customerName: "Walk-in Sample",
      customerMobile: "9876543210",
      items: const [
        {"productName": "Filter Coffee", "quantity": 1, "unitPrice": 169.49, "lineTotal": 169.49},
        {"productName": "Masala Croissant", "quantity": 2, "unitPrice": 90.00, "lineTotal": 180.00},
      ],
      subTotal: 349.49,
      discountAmount: 0.0,
      taxableAmount: 349.49,
      taxAmount: 62.90,
      grandTotal: 412.39,
      paymentMode: "Cash",
      paidAmount: 420.00,
      balanceAmount: 0.0,
      upiId: upiId,
      footerNote: design.thankYouMessage,
    );
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final ok = await PrinterDriverService.verifyHardwarePrint(effectiveConfig, bytes);
      state = state.copyWith(
        isPrinting: false,
        successMessage: ok ? "Sample receipt sent to '${config.printerName}'." : null,
        errorMessage: ok ? null : "Sample receipt could not be confirmed by '${config.printerName}'.",
      );
      return ok;
    } catch (e) {
      state = state.copyWith(
        isPrinting: false,
        errorMessage: "Sample receipt failed: $e",
      );
      return false;
    }
  }

  /// Prints a Kitchen Order Token (KOT) directly to the target printer.
  Future<bool> directPrintToken({
    required PrinterConfigurationModel config,
    required List<TokenItemModel> items,
    required String orderId,
    required String tokenNumber,
    bool isEstimate = false,
  }) async {
    final bytes = EscPosGenerator.buildTokenReceipt(
      items: items,
      orderId: orderId,
      tokenNumber: tokenNumber,
      isEstimate: isEstimate,
      config: config,
    );
    return directPrintRaw(config, bytes);
  }

  static const _defaultFallbackPrinter = PrinterConfigurationModel(
    id: 1,
    printerName: "LS (PMN-1.5-EC2518)",
    connectionType: PrinterConnectionType.bluetooth,
    bluetoothMacAddress: "66:32:35:57:B0:8D",
    paperSize: PrinterPaperSize.mm58,
    characterColumns: 32,
    isDefault: true,
    autoCutReceipt: true,
    printQrCode: true,
    isActive: true,
  );

  /// Prints a retail invoice directly to the selected or default thermal receipt printer (58mm or 80mm).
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
  }) async {
    // 1. Resolve configured printer strictly from user selection / default printer
    final targetPrinter = printer ??
        state.defaultPrinter ??
        (state.printers.isNotEmpty
            ? state.printers.firstWhere((p) => p.isActive, orElse: () => state.printers.first)
            : _defaultFallbackPrinter);

    final itemsList = invoice.items.map((it) => {
      "productName": it.productNameSnapshot,
      "quantity": it.quantity,
      "unitPrice": it.unitPrice,
      "lineTotal": it.lineTotal,
    }).toList();

    final paymentMode = invoice.payments.isNotEmpty
        ? invoice.payments.first.paymentModeName
        : "Cash";

    final splitPayments = invoice.payments
        .map((p) => {
              "mode": p.paymentModeName,
              "amount": p.amount,
            })
        .toList();

    final effectivePrinter = targetPrinter.copyWith(receiptDesign: state.receiptDesign);
    var resolvedCompany = state.companyProfile;
    if (resolvedCompany == null && _companyRepository != null) {
      try {
        resolvedCompany = await _companyRepository.getLocalProfile();
      } catch (_) {}
    }

    final resolvedShop = resolvedCompany?.shop;
    final resolvedAddressParts = [
      resolvedShop?.addressLine1,
      resolvedShop?.addressLine2,
      resolvedShop?.city,
      resolvedShop?.pincode,
    ].where((e) => e != null && e.trim().isNotEmpty).join(", ");
    final resolvedContact = (resolvedShop?.contactNumber.isNotEmpty ?? false)
        ? resolvedShop!.contactNumber
        : resolvedCompany?.mobileNumber;
    final resolvedShopName = shopName ??
        (invoice.shopName.isNotEmpty
            ? invoice.shopName
            : ((resolvedShop?.shopName.isNotEmpty ?? false)
                ? resolvedShop!.shopName
                : (resolvedCompany?.companyName.isNotEmpty ?? false)
                    ? resolvedCompany!.companyName
                    : "ListPos Retail Store"));

    final bytes = EscPosGenerator.buildInvoiceReceipt(
      config: effectivePrinter,
      design: state.receiptDesign,
      shopName: resolvedShopName,
      invoiceNumber: invoice.invoiceNumber,
      cashierName: cashierName ?? (invoice.cashierName.isNotEmpty ? invoice.cashierName : "Counter"),
      customerName: invoice.customerName ?? "",
      customerMobile: invoice.customerMobile ?? "",
      items: itemsList,
      subTotal: invoice.subTotal,
      discountAmount: invoice.discountAmount,
      taxableAmount: invoice.taxableAmount,
      taxAmount: invoice.taxAmount,
      grandTotal: invoice.grandTotal,
      paymentMode: paymentMode,
      splitPayments: splitPayments,
      upiId: upiId,
      footerNote: state.receiptDesign.thankYouMessage.isNotEmpty
          ? state.receiptDesign.thankYouMessage
          : targetPrinter.footerCustomText,
      invoiceDateUtc: invoice.invoiceDateUtc,
      paidAmount: invoice.paidAmount,
      balanceAmount: invoice.balanceAmount,
      shopAddress: shopAddress ?? (resolvedAddressParts.isNotEmpty ? resolvedAddressParts : null),
      shopContact: shopContact ?? resolvedContact,
      gstin: gstin ?? resolvedCompany?.gstin,
      isIgst: isIgst,
    );

    final copies = targetPrinter.printCopies.clamp(1, 5);
    bool allOk = true;
    for (int c = 0; c < copies; c++) {
      final ok = await directPrintRaw(targetPrinter, bytes);
      if (!ok) {
        allOk = false;
        break;
      }
    }
    return allOk;
  }

  void clearMessages() {
    state = state.copyWith(errorMessage: null, successMessage: null);
  }
}
