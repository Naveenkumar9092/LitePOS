import "dart:convert";
import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:go_router/go_router.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../core/routing/route_names.dart";
import "../../../core/theme/app_colors.dart";
import "../../../shared/widgets/app_toast.dart";
import "../../authentication/presentation/auth_state.dart";
import "../../billing/models/billing_invoice_model.dart";
import "../../billing/presentation/widgets/receipt_preview_dialog.dart";
import "../../company/data/company_repository.dart";
import "../../company/models/company_model.dart";
import "../models/printer_model.dart";
import "../models/receipt_design_model.dart";
import "hardware_state.dart";
import "widgets/live_receipt_preview_panel.dart";
import "widgets/printer_config_panel.dart";
import "widgets/printer_ui_helpers.dart";
import "widgets/receipt_design_panel.dart";
import "widgets/test_print_panel.dart";

class HardwareSettingsScreen extends ConsumerStatefulWidget {
  final PrinterSettingsSection initialSection;

  const HardwareSettingsScreen({
    super.key,
    this.initialSection = PrinterSettingsSection.configuration,
  });

  @override
  ConsumerState<HardwareSettingsScreen> createState() => _HardwareSettingsScreenState();
}

class _HardwareSettingsScreenState extends ConsumerState<HardwareSettingsScreen> {
  PrinterConfigurationModel? _draftPrinter;
  ReceiptDesignModel? _draftDesign;
  PrinterConfigurationModel? _savedPrinterBaseline;
  ReceiptDesignModel? _savedDesignBaseline;
  CompanyProfileModel? _companyProfile;
  late PrinterSettingsSection _activeSection;
  int _mobileTabIndex = 0; // 0: Config, 1: Design, 2: Test Print, 3: Preview
  String? _lastTestMessage;
  bool? _lastTestSuccess;

  static const _fallbackNewPrinter = PrinterConfigurationModel(
    id: 0,
    printerName: "LS (PMN-1.5-EC2518)",
    printerModel: "PMN-1.5-EC2518",
    connectionType: PrinterConnectionType.bluetooth,
    bluetoothMacAddress: "66:32:35:57:B0:8D",
    paperSize: PrinterPaperSize.mm58,
    characterColumns: 32,
    autoCutReceipt: true,
    openCashDrawer: false,
    printQrCode: true,
    isDefault: true,
  );

  @override
  void initState() {
    super.initState();
    _activeSection = widget.initialSection;
    _mobileTabIndex = widget.initialSection.index;
    _loadCompanyInfo();
  }

  @override
  void didUpdateWidget(covariant HardwareSettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      setState(() {
        _activeSection = widget.initialSection;
        _mobileTabIndex = widget.initialSection.index;
      });
    }
  }

  Future<void> _loadCompanyInfo() async {
    try {
      final profile = await ref.read(companyRepositoryProvider).getProfile();
      if (mounted) {
        setState(() => _companyProfile = profile);
      }
    } catch (_) {}
  }

  void _ensureDraftInitialized(HardwareState hwState) {
    if (_draftPrinter == null) {
      final active = hwState.defaultPrinter ??
          (hwState.printers.isNotEmpty ? hwState.printers.first : _fallbackNewPrinter);
      _draftPrinter = active;
      _draftDesign = hwState.receiptDesign;
      _savedPrinterBaseline = active;
      _savedDesignBaseline = hwState.receiptDesign;
    }
    _draftDesign ??= hwState.receiptDesign;
    _savedDesignBaseline ??= hwState.receiptDesign;
  }

  bool get _hasUnsavedChanges {
    if (_draftPrinter == null ||
        _savedPrinterBaseline == null ||
        _draftDesign == null ||
        _savedDesignBaseline == null) {
      return false;
    }
    return jsonEncode(_draftPrinter!.toJson()) != jsonEncode(_savedPrinterBaseline!.toJson()) ||
        jsonEncode(_draftDesign!.toJson()) != jsonEncode(_savedDesignBaseline!.toJson());
  }

  void _resetChanges() {
    if (_savedPrinterBaseline == null || _savedDesignBaseline == null) return;
    setState(() {
      _draftPrinter = _savedPrinterBaseline;
      _draftDesign = _savedDesignBaseline;
    });
    AppToast.showInfo(context, "Reverted unsaved changes.");
  }

  BillingInvoiceModel _buildSampleInvoice() {
    final now = DateTime.now().toUtc();
    final shopName = (_companyProfile?.shop?.shopName.isNotEmpty ?? false)
        ? _companyProfile!.shop!.shopName
        : ((_companyProfile?.companyName.isNotEmpty ?? false)
            ? _companyProfile!.companyName
            : "LitePOS Main Store");
    return BillingInvoiceModel(
      invoiceId: 9001,
      invoiceGuid: "sample-preview-001",
      invoiceNumber: "INV-20261212-0002",
      companyId: _companyProfile?.companyId ?? 1,
      companyName: _companyProfile?.companyName ?? "ListPos Retail",
      shopId: _companyProfile?.shop?.shopId ?? 1,
      shopName: shopName,
      customerId: 101,
      customerName: "Karthik R",
      customerMobile: "9876543210",
      cashierId: 2,
      cashierName: "Anupriya",
      deviceId: "POS-01",
      invoiceDateUtc: now,
      subTotal: 349.49,
      discountAmount: 0.0,
      taxableAmount: 349.49,
      taxAmount: 62.90,
      grandTotal: 412.39,
      paidAmount: 420.00,
      balanceAmount: 0.0,
      paymentStatus: 2,
      invoiceStatus: 1,
      syncStatus: 1,
      items: [
        BillingInvoiceItemModel(
          invoiceDetailId: 1,
          invoiceId: 9001,
          productId: 11,
          productNameSnapshot: "Filter Coffee",
          unitPrice: 169.49,
          quantity: 1,
          taxPercentage: 18,
          taxAmount: 30.51,
          lineTotal: 169.49,
        ),
        BillingInvoiceItemModel(
          invoiceDetailId: 2,
          invoiceId: 9001,
          productId: 12,
          productNameSnapshot: "Cold Brew Tonic Espresso",
          unitPrice: 90.00,
          quantity: 2,
          taxPercentage: 18,
          taxAmount: 32.39,
          lineTotal: 180.00,
        ),
      ],
      payments: [
        BillingPaymentModel(
          paymentId: 1,
          paymentGuid: "pay-preview-1",
          invoiceId: 9001,
          paymentMode: 1,
          paymentModeName: "Cash",
          amount: 420.00,
          paymentStatus: 2,
          createdAtUtc: now,
        ),
      ],
      createdAtUtc: now,
    );
  }

  Future<void> _handleTestConnection() async {
    final printer = _draftPrinter;
    if (printer == null) return;
    final ok = await ref.read(hardwareNotifierProvider.notifier).testConnection(printer);
    if (!mounted) return;
    final hwState = ref.read(hardwareNotifierProvider);
    final msg = hwState.printerStatusMessage ??
        (ok ? "Connected successfully." : "Printer unavailable.");
    setState(() {
      _lastTestMessage = msg;
      _lastTestSuccess = ok;
    });
    if (ok) {
      AppToast.showSuccess(context, msg);
    } else {
      AppToast.showWarning(context, msg);
    }
  }

  Future<void> _handleTestPrint() async {
    final printer = _draftPrinter;
    if (printer == null) return;
    final ok = await ref.read(hardwareNotifierProvider.notifier).directTestPrint(printer);
    if (!mounted) return;
    final hwState = ref.read(hardwareNotifierProvider);
    final msg = ok
        ? (hwState.successMessage ?? "Test print completed.")
        : (hwState.errorMessage ?? "Printing failed: printer did not confirm.");
    setState(() {
      _lastTestMessage = msg;
      _lastTestSuccess = ok;
    });
    if (ok) {
      AppToast.showSuccess(context, msg);
    } else {
      AppToast.showError(context, msg);
    }
  }

  Future<void> _handlePrintSampleReceipt() async {
    final printer = _draftPrinter;
    final design = _draftDesign;
    if (printer == null || design == null) return;
    final shopName = (_companyProfile?.shop?.shopName.isNotEmpty ?? false)
        ? _companyProfile!.shop!.shopName
        : (_companyProfile?.companyName ?? "LitePOS Main Store");
    final ok = await ref.read(hardwareNotifierProvider.notifier).directPrintSampleReceipt(
          config: printer,
          design: design,
          shopName: shopName,
          shopAddress: _companyProfile?.shop?.addressLine1,
          shopContact: _companyProfile?.shop?.contactNumber ?? _companyProfile?.mobileNumber,
          gstin: _companyProfile?.gstin,
        );
    if (!mounted) return;
    final hwState = ref.read(hardwareNotifierProvider);
    final msg = ok
        ? (hwState.successMessage ?? "Sample receipt printed successfully.")
        : (hwState.errorMessage ?? "Sample receipt printing failed.");
    setState(() {
      _lastTestMessage = msg;
      _lastTestSuccess = ok;
    });
    if (ok) {
      AppToast.showSuccess(context, msg);
    } else {
      AppToast.showError(context, msg);
    }
  }

  Future<void> _handleSaveConfiguration() async {
    final printer = _draftPrinter;
    final design = _draftDesign;
    if (printer == null || design == null) return;
    if (printer.printerName.trim().isEmpty) {
      AppToast.showWarning(context, "Please enter a Printer Name before saving.");
      return;
    }

    final ok = await ref.read(hardwareNotifierProvider.notifier).saveConfiguration(
          printer: printer,
          design: design,
        );
    if (!mounted) return;
    final hwState = ref.read(hardwareNotifierProvider);
    if (ok) {
      final savedP = hwState.defaultPrinter ?? printer;
      final savedD = hwState.receiptDesign;
      setState(() {
        _draftPrinter = savedP;
        _draftDesign = savedD;
        _savedPrinterBaseline = savedP;
        _savedDesignBaseline = savedD;
      });
      AppToast.showSuccess(context, "Printer settings & receipt design saved.");
    } else {
      AppToast.showError(context, hwState.errorMessage ?? "Failed to save changes.");
    }
  }

  Future<void> _handlePrintPreview() async {
    final printer = _draftPrinter;
    final design = _draftDesign;
    if (printer == null || design == null) return;
    await showDialog(
      context: context,
      builder: (_) => ReceiptPreviewDialog(
        invoice: _buildSampleInvoice(),
        overridePrinter: printer.copyWith(receiptDesign: design),
        overrideDesign: design,
      ),
    );
  }

  Future<void> _handleRefresh() async {
    await ref.read(hardwareNotifierProvider.notifier).loadPrinters();
    if (!mounted) return;
    final fresh = ref.read(hardwareNotifierProvider);
    final active = fresh.defaultPrinter ??
        (fresh.printers.isNotEmpty ? fresh.printers.first : _draftPrinter);
    setState(() {
      _draftPrinter = active;
      _draftDesign = fresh.receiptDesign;
      _savedPrinterBaseline = active;
      _savedDesignBaseline = fresh.receiptDesign;
    });
    AppToast.showInfo(context, "Printer settings refreshed.");
  }

  void _selectSection(PrinterSettingsSection section) {
    setState(() {
      _activeSection = section;
      _mobileTabIndex = section.index;
    });
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    switch (section) {
      case PrinterSettingsSection.configuration:
        router.go(RouteNames.printerConfiguration);
        break;
      case PrinterSettingsSection.design:
        router.go(RouteNames.receiptDesign);
        break;
      case PrinterSettingsSection.testPrint:
        router.go(RouteNames.printerTestPrint);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authNotifierProvider).user;

    // Defense-in-depth RBAC guard: Admin-only module (blocks SAdmin & Cashier)
    if (user == null || !user.isAdmin) {
      return Scaffold(
        body: Center(
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 48, color: AppColors.error),
                  const SizedBox(height: 12),
                  Text(
                    "Admin Access Only",
                    style: GoogleFonts.dmSans(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Only Admin users can configure printers and receipt design.",
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dmSans(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final hwState = ref.watch(hardwareNotifierProvider);
    _ensureDraftInitialized(hwState);
    final printer = _draftPrinter!;
    final design = _draftDesign!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isBusy = hwState.isLoading || hwState.isPrinting;
    final bool dirty = _hasUnsavedChanges;

    final configWidget = PrinterConfigPanel(
      printers: hwState.printers,
      draftPrinter: printer,
      draftDesign: design,
      discoveredPrinters: hwState.discoveredPrinters,
      isScanning: hwState.isScanning,
      isPrinterOnline: hwState.isPrinterOnline,
      printerStatusMessage: hwState.printerStatusMessage,
      onSelectExistingPrinter: (selected) {
        setState(() {
          _draftPrinter = selected;
          _draftDesign = selected.receiptDesign;
        });
      },
      onNewPrinter: () {
        setState(() {
          _draftPrinter = const PrinterConfigurationModel(
            id: 0,
            printerName: "",
            printerModel: "",
            connectionType: PrinterConnectionType.bluetooth,
            paperSize: PrinterPaperSize.mm58,
            characterColumns: 32,
            isDefault: false,
          );
        });
      },
      onPrinterChanged: (updated) => setState(() => _draftPrinter = updated),
      onDesignChanged: (updated) {
        setState(() {
          _draftDesign = updated;
          _draftPrinter = _draftPrinter?.copyWith(receiptDesign: updated);
        });
      },
      onScanPrinters: (type) => ref.read(hardwareNotifierProvider.notifier).scanPrinters(type),
    );

    final designWidget = ReceiptDesignPanel(
      design: design,
      onChanged: (updated) {
        setState(() {
          _draftDesign = updated;
          _draftPrinter = _draftPrinter?.copyWith(receiptDesign: updated);
        });
      },
      onResetDefaults: () {
        const fresh = ReceiptDesignModel();
        setState(() {
          _draftDesign = fresh;
          _draftPrinter = _draftPrinter?.copyWith(receiptDesign: fresh);
        });
      },
    );

    final testPrintWidget = TestPrintPanel(
      printer: printer,
      isPrinterOnline: hwState.isPrinterOnline,
      statusMessage: hwState.printerStatusMessage,
      lastActionResult: _lastTestMessage,
      lastActionSuccess: _lastTestSuccess,
      isBusy: isBusy,
      onTestConnection: _handleTestConnection,
      onPrintTestReceipt: _handleTestPrint,
      onPrintSampleReceipt: _handlePrintSampleReceipt,
    );

    final previewWidget = LiveReceiptPreviewPanel(
      printer: printer,
      design: design,
      company: _companyProfile,
      isBusy: isBusy,
      onPrintPreview: _handlePrintPreview,
    );

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B1416) : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth;
            final bool isWide3Col = maxW >= 1200;
            final bool isTwoCol = maxW >= 780 && maxW < 1200;
            final bool isMobile = maxW < 780;

            return Column(
              children: [
                // 1. Top Header Bar
                _buildTopHeader(
                  printer: printer,
                  isPrinterOnline: hwState.isPrinterOnline,
                  isBusy: isBusy,
                  hasUnsavedChanges: dirty,
                  isCompact: isMobile,
                  isDark: isDark,
                ),

                // 2. Scrollable Main Workspace
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(isMobile ? 12 : 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Compact Connection Status Summary Card
                        _buildStatusSummaryStrip(
                          printer: printer,
                          isPrinterOnline: hwState.isPrinterOnline,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),

                        // Main Content Area
                        if (isWide3Col) ...[
                          if (_activeSection == PrinterSettingsSection.testPrint)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 7,
                                  child: Column(
                                    children: [
                                      _buildWorkspaceTabBar(isDark: isDark),
                                      const SizedBox(height: 14),
                                      testPrintWidget,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 18),
                                SizedBox(width: 400, child: previewWidget),
                              ],
                            )
                          else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 4, child: configWidget),
                                const SizedBox(width: 16),
                                Expanded(flex: 4, child: designWidget),
                                const SizedBox(width: 16),
                                SizedBox(width: 390, child: previewWidget),
                              ],
                            ),
                        ] else if (isTwoCol) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _buildWorkspaceTabBar(isDark: isDark),
                                    const SizedBox(height: 14),
                                    if (_activeSection == PrinterSettingsSection.configuration)
                                      configWidget
                                    else if (_activeSection == PrinterSettingsSection.design)
                                      designWidget
                                    else
                                      testPrintWidget,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 18),
                              SizedBox(
                                width: maxW >= 980 ? 390 : 340,
                                child: previewWidget,
                              ),
                            ],
                          ),
                        ] else ...[
                          // Mobile Single Column + Preview below or selectable tab
                          _buildMobileSectionSwitcher(isDark: isDark),
                          const SizedBox(height: 14),
                          if (_mobileTabIndex == 0)
                            configWidget
                          else if (_mobileTabIndex == 1)
                            designWidget
                          else if (_mobileTabIndex == 2)
                            testPrintWidget
                          else
                            previewWidget,
                          if (_mobileTabIndex != 3) ...[
                            const SizedBox(height: 16),
                            previewWidget,
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopHeader({
    required PrinterConfigurationModel printer,
    required bool? isPrinterOnline,
    required bool isBusy,
    required bool hasUnsavedChanges,
    required bool isCompact,
    required bool isDark,
  }) {
    final statusColor = isPrinterOnline == true
        ? AppColors.success
        : isPrinterOnline == false
            ? AppColors.error
            : PrinterUiColors.mutedText;
    final statusText = isPrinterOnline == true
        ? "Connected"
        : isPrinterOnline == false
            ? "Disconnected"
            : "Ready";

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 14 : 24, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF132225) : Colors.white,
        border: Border(
          bottom: BorderSide(color: isDark ? Colors.white12 : PrinterUiColors.borderLight),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "Printer Settings",
                    style: GoogleFonts.dmSans(
                      fontSize: isCompact ? 21 : 24,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : PrinterUiColors.navyHeading,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (hasUnsavedChanges) ...[
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Text(
                        "Unsaved changes",
                        style: GoogleFonts.dmSans(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                "Configure your thermal printer and customize receipt appearance.",
                style: GoogleFonts.dmSans(
                  fontSize: 13,
                  color: isDark ? Colors.white60 : PrinterUiColors.mutedText,
                ),
              ),
            ],
          ),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Printer Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: statusColor),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),

              // Refresh
              SizedBox(
                height: 38,
                child: OutlinedButton.icon(
                  onPressed: isBusy ? null : _handleRefresh,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text("Refresh", style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ),

              if (hasUnsavedChanges)
                SizedBox(
                  height: 38,
                  child: TextButton(
                    onPressed: isBusy ? null : _resetChanges,
                    child: Text(
                      "Reset Changes",
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: PrinterUiColors.mutedText,
                      ),
                    ),
                  ),
                ),

              // Test Print
              SizedBox(
                height: 38,
                child: OutlinedButton.icon(
                  onPressed: isBusy ? null : _handleTestPrint,
                  icon: const Icon(Icons.print_outlined, size: 16),
                  label: Text("Test Print", style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ),

              // Save Changes
              SizedBox(
                height: 38,
                child: ElevatedButton.icon(
                  onPressed: isBusy ? null : _handleSaveConfiguration,
                  icon: isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded, size: 17),
                  label: Text(
                    isBusy ? "Saving..." : "Save Changes",
                    style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusSummaryStrip({
    required PrinterConfigurationModel printer,
    required bool? isPrinterOnline,
    required bool isDark,
  }) {
    final Color surfaceColor = isDark ? const Color(0xFF132225) : Colors.white;
    final Color borderColor = isDark ? Colors.white12 : PrinterUiColors.borderLight;
    final String statusValue = isPrinterOnline == true
        ? "Connected"
        : isPrinterOnline == false
            ? "Disconnected"
            : "Ready";
    final Color statusColor = isPrinterOnline == true
        ? AppColors.success
        : isPrinterOnline == false
            ? AppColors.error
            : AppColors.primaryDark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 10,
        children: [
          _summaryCell(
            icon: Icons.print_rounded,
            label: "Connected Printer",
            value: printer.printerName.isNotEmpty ? printer.printerName : "Unnamed Printer",
            isDark: isDark,
          ),
          _summaryCell(
            icon: printer.connectionType == PrinterConnectionType.bluetooth
                ? Icons.bluetooth_rounded
                : printer.connectionType == PrinterConnectionType.usb
                    ? Icons.usb_rounded
                    : Icons.lan_outlined,
            label: "Connection",
            value: printer.connectionType == PrinterConnectionType.network
                ? "LAN / Network"
                : printer.connectionType.name.toUpperCase(),
            isDark: isDark,
          ),
          _summaryCell(
            icon: Icons.straighten_rounded,
            label: "Paper Width",
            value: printer.is58mm ? "58mm (${printer.effectiveColumns} Col)" : "80mm (${printer.effectiveColumns} Col)",
            isDark: isDark,
          ),
          _summaryCell(
            icon: Icons.sensors_rounded,
            label: "Connection Status",
            value: statusValue,
            valueColor: statusColor,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _summaryCell({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
    required bool isDark,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: PrinterUiColors.mutedText),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w500, color: PrinterUiColors.mutedText),
            ),
            Text(
              value,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: valueColor ?? (isDark ? Colors.white : PrinterUiColors.navyHeading),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWorkspaceTabBar({required bool isDark}) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF132225) : const Color(0xFFE2E8F0).withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          _tabPill(
            label: "Printer Configuration",
            icon: Icons.tune_rounded,
            selected: _activeSection == PrinterSettingsSection.configuration,
            onTap: () => _selectSection(PrinterSettingsSection.configuration),
            isDark: isDark,
          ),
          _tabPill(
            label: "Receipt Design",
            icon: Icons.design_services_outlined,
            selected: _activeSection == PrinterSettingsSection.design,
            onTap: () => _selectSection(PrinterSettingsSection.design),
            isDark: isDark,
          ),
          _tabPill(
            label: "Test Print",
            icon: Icons.print_outlined,
            selected: _activeSection == PrinterSettingsSection.testPrint,
            onTap: () => _selectSection(PrinterSettingsSection.testPrint),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _tabPill({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? const Color(0xFF1E363B) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? AppColors.primaryDark : PrinterUiColors.mutedText,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? (isDark ? Colors.white : PrinterUiColors.navyHeading)
                        : PrinterUiColors.mutedText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileSectionSwitcher({required bool isDark}) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _mobileChip("Printer Setup", 0, isDark),
          const SizedBox(width: 8),
          _mobileChip("Receipt Design", 1, isDark),
          const SizedBox(width: 8),
          _mobileChip("Test Print", 2, isDark),
          const SizedBox(width: 8),
          _mobileChip("Live Preview", 3, isDark),
        ],
      ),
    );
  }

  Widget _mobileChip(String label, int idx, bool isDark) {
    final selected = _mobileTabIndex == idx;
    return ChoiceChip(
      label: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? Colors.white : (isDark ? Colors.white70 : PrinterUiColors.slateBody),
        ),
      ),
      selected: selected,
      selectedColor: AppColors.primary,
      onSelected: (_) => setState(() => _mobileTabIndex = idx),
    );
  }
}
