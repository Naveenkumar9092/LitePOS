import "package:flutter/material.dart";
import "package:google_fonts/google_fonts.dart";
import "package:intl/intl.dart";
import "../../../../core/theme/app_colors.dart";
import "../../../company/models/company_model.dart";
import "../../models/printer_model.dart";
import "../../models/receipt_design_model.dart";
import "printer_ui_helpers.dart";

class LiveReceiptPreviewPanel extends StatefulWidget {
  final PrinterConfigurationModel printer;
  final ReceiptDesignModel design;
  final CompanyProfileModel? company;
  final bool isBusy;
  final Future<void> Function() onPrintPreview;

  const LiveReceiptPreviewPanel({
    super.key,
    required this.printer,
    required this.design,
    required this.company,
    required this.isBusy,
    required this.onPrintPreview,
  });

  @override
  State<LiveReceiptPreviewPanel> createState() => _LiveReceiptPreviewPanelState();
}

class _LiveReceiptPreviewPanelState extends State<LiveReceiptPreviewPanel> {
  bool? _previewIs58mmOverride;
  bool _previewWithCustomer = true;
  bool _previewWithGst = true;

  @override
  void didUpdateWidget(covariant LiveReceiptPreviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.printer.is58mm != widget.printer.is58mm) {
      _previewIs58mmOverride = null;
    }
  }

  TextAlign _toTextAlign(ReceiptAlignment align) {
    switch (align) {
      case ReceiptAlignment.left:
        return TextAlign.left;
      case ReceiptAlignment.right:
        return TextAlign.right;
      case ReceiptAlignment.center:
        return TextAlign.center;
    }
  }

  CrossAxisAlignment _toCrossAxis(ReceiptAlignment align) {
    switch (align) {
      case ReceiptAlignment.left:
        return CrossAxisAlignment.start;
      case ReceiptAlignment.right:
        return CrossAxisAlignment.end;
      case ReceiptAlignment.center:
        return CrossAxisAlignment.center;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surfaceColor = isDark ? const Color(0xFF132225) : Colors.white;
    final Color borderColor = isDark ? Colors.white12 : PrinterUiColors.borderLight;

    final bool configured58 = widget.printer.is58mm;
    final bool effective58 = _previewIs58mmOverride ?? configured58;
    final bool widthMismatch = effective58 != configured58;
    final int previewCols = effective58
        ? (configured58 ? widget.printer.effectiveColumns : 32)
        : (!configured58 ? widget.printer.effectiveColumns : 48);

    final double paperVisualWidth = effective58 ? 276 : 344;
    final double fontScale = switch (widget.printer.fontSize) {
      PrinterFontSize.small => 0.9,
      PrinterFontSize.normal => 1.0,
      PrinterFontSize.large => 1.1,
    };

    final shopName = (widget.company?.shop?.shopName.isNotEmpty ?? false)
        ? widget.company!.shop!.shopName
        : ((widget.company?.companyName.isNotEmpty ?? false)
            ? widget.company!.companyName
            : "LitePOS Main Store");
    final shopAddress = [
      widget.company?.shop?.addressLine1,
      widget.company?.shop?.city,
      widget.company?.shop?.pincode,
    ].where((e) => e != null && e.trim().isNotEmpty).join(", ");
    final phone = (widget.company?.shop?.contactNumber.isNotEmpty ?? false)
        ? widget.company!.shop!.contactNumber
        : (widget.company?.mobileNumber ?? "9876543210");
    final gstin = widget.company?.gstin?.trim() ?? "33ABCDE1234F1Z5";
    final dateStr = DateFormat("dd-MM-yyyy hh:mm a").format(DateTime.now());
    final design = widget.design;

    const sampleItems = [
      {"name": "Filter Coffee", "qty": 1, "rate": 169.49, "amount": 169.49},
      {"name": "Cold Brew Tonic Espresso", "qty": 2, "rate": 90.00, "amount": 180.00},
    ];
    const subtotal = 349.49;
    const discount = 0.0;
    const taxable = 349.49;
    final cgst = _previewWithGst ? 31.45 : 0.0;
    final sgst = _previewWithGst ? 31.45 : 0.0;
    final grandTotal = _previewWithGst ? 412.39 : 349.49;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          SectionGroupHeader(
            icon: Icons.receipt_long_outlined,
            title: "Live Receipt Preview",
            subtitle: "${effective58 ? '58mm' : '80mm'} • $previewCols Columns",
            trailing: SizedBox(
              height: 36,
              child: OutlinedButton.icon(
                onPressed: widget.isBusy ? null : widget.onPrintPreview,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: Text("Full Preview", style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Preview Width Selector & Mismatch Notice
          Row(
            children: [
              Expanded(
                child: _widthSelectorButton(
                  label: "58mm",
                  selected: effective58,
                  onTap: () => setState(() => _previewIs58mmOverride = true),
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _widthSelectorButton(
                  label: "80mm",
                  selected: !effective58,
                  onTap: () => setState(() => _previewIs58mmOverride = false),
                  isDark: isDark,
                ),
              ),
            ],
          ),

          if (widthMismatch) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 15, color: AppColors.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "Previewing ${effective58 ? '58mm' : '80mm'} — active printer profile is ${configured58 ? '58mm' : '80mm'}.",
                      style: GoogleFonts.dmSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),

          // Sample Data Selectors (With Customer / Without Customer, GST Bill / Non-GST Bill)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _sampleToggleChip(
                label: "With Customer",
                selected: _previewWithCustomer,
                onTap: () => setState(() => _previewWithCustomer = true),
                isDark: isDark,
              ),
              _sampleToggleChip(
                label: "Without Customer",
                selected: !_previewWithCustomer,
                onTap: () => setState(() => _previewWithCustomer = false),
                isDark: isDark,
              ),
              _sampleToggleChip(
                label: "GST Bill",
                selected: _previewWithGst,
                onTap: () => setState(() => _previewWithGst = true),
                isDark: isDark,
              ),
              _sampleToggleChip(
                label: "Non-GST Bill",
                selected: !_previewWithGst,
                onTap: () => setState(() => _previewWithGst = false),
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Realistic Thermal Paper Canvas Backdrop
          Container(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0B1416) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Center(
              child: Container(
                width: paperVisualWidth,
                padding: EdgeInsets.symmetric(horizontal: effective58 ? 11 : 15, vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.09),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: DefaultTextStyle(
                  style: TextStyle(
                    fontFamily: "monospace",
                    fontSize: (effective58 ? 10.5 : 11.5) * fontScale,
                    color: Colors.black87,
                    height: 1.38,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header & Branding
                      Column(
                        crossAxisAlignment: _toCrossAxis(design.headerAlignment),
                        children: [
                          if (design.showListPosLogo)
                            Text(
                              "LISTPOS",
                              textAlign: _toTextAlign(design.headerAlignment),
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13 * fontScale,
                                letterSpacing: 1.6,
                              ),
                            ),
                          if (design.showShopLogo)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Icon(Icons.storefront_rounded, size: 22 * fontScale, color: Colors.black87),
                            ),
                          if (design.showShopName)
                            Text(
                              shopName,
                              textAlign: _toTextAlign(design.headerAlignment),
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13 * fontScale),
                            ),
                          if (design.showShopAddress && shopAddress.isNotEmpty)
                            Text(
                              shopAddress,
                              textAlign: _toTextAlign(design.headerAlignment),
                              style: TextStyle(fontSize: 9.5 * fontScale),
                            ),
                          if (design.showPhoneNumber && phone.isNotEmpty)
                            Text(
                              "Phone: $phone",
                              textAlign: _toTextAlign(design.headerAlignment),
                              style: TextStyle(fontSize: 9.5 * fontScale),
                            ),
                          if (design.showGstin && gstin.isNotEmpty)
                            Text(
                              "GSTIN: $gstin",
                              textAlign: _toTextAlign(design.headerAlignment),
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 9.5 * fontScale),
                            ),
                        ],
                      ),

                      _dashedDivider(effective58),
                      Center(
                        child: Text(
                          "TAX INVOICE",
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11 * fontScale, letterSpacing: 0.6),
                        ),
                      ),
                      _dashedDivider(effective58),

                      // Invoice Information
                      if (design.showBillNumber)
                        const Text("Bill No: INV-20261212-0002", style: TextStyle(fontWeight: FontWeight.bold)),
                      if (design.showDateTime) Text("Date: $dateStr"),
                      if (design.showCashierName) const Text("Cashier: Anupriya"),

                      // Customer Information (Conditional)
                      if (_previewWithCustomer && (design.showCustomerName || design.showCustomerMobile)) ...[
                        _dashedDivider(effective58),
                        if (design.showCustomerName)
                          const Text("Customer: Karthik R", style: TextStyle(fontWeight: FontWeight.bold)),
                        if (design.showCustomerMobile) const Text("Mobile: 9876543210"),
                      ],

                      _dashedDivider(effective58),

                      // Product Table
                      if (effective58) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(design.showItemName ? "Item" : "", style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text(design.showQuantity ? "Qty" : "", style: const TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                        _dashedDivider(effective58),
                        ...sampleItems.asMap().entries.map((entry) {
                          final i = entry.key + 1;
                          final item = entry.value;
                          final name = item["name"] as String;
                          final label = design.showSerialNumber ? "$i. $name" : name;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (design.showItemName || design.showQuantity)
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          design.showItemName ? label : "#$i",
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      if (design.showQuantity)
                                        Text("${item['qty']}", style: const TextStyle(fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                if (design.showRate)
                                  _kvRow("Rate:", "Rs.${(item['rate'] as double).toStringAsFixed(2)}"),
                                if (design.showAmount)
                                  _kvRow("Amount:", "Rs.${(item['amount'] as double).toStringAsFixed(2)}", bold: true),
                              ],
                            ),
                          );
                        }),
                      ] else ...[
                        Row(
                          children: [
                            if (design.showSerialNumber)
                              const SizedBox(width: 22, child: Text("#", style: TextStyle(fontWeight: FontWeight.bold))),
                            if (design.showItemName)
                              const Expanded(flex: 4, child: Text("Item", style: TextStyle(fontWeight: FontWeight.bold))),
                            if (design.showQuantity)
                              const SizedBox(width: 30, child: Text("Qty", textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold))),
                            if (design.showRate)
                              const SizedBox(width: 56, child: Text("Rate", textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold))),
                            if (design.showAmount)
                              const SizedBox(width: 64, child: Text("Amount", textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                        ),
                        _dashedDivider(effective58),
                        ...sampleItems.asMap().entries.map((entry) {
                          final i = entry.key + 1;
                          final item = entry.value;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (design.showSerialNumber) SizedBox(width: 22, child: Text("$i")),
                                if (design.showItemName) Expanded(flex: 4, child: Text("${item['name']}")),
                                if (design.showQuantity)
                                  SizedBox(width: 30, child: Text("${item['qty']}", textAlign: TextAlign.right)),
                                if (design.showRate)
                                  SizedBox(width: 56, child: Text((item['rate'] as double).toStringAsFixed(2), textAlign: TextAlign.right)),
                                if (design.showAmount)
                                  SizedBox(
                                    width: 64,
                                    child: Text(
                                      (item['amount'] as double).toStringAsFixed(2),
                                      textAlign: TextAlign.right,
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        }),
                      ],

                      _dashedDivider(effective58),

                      // Summary
                      if (design.showSubtotal) _kvRow("Subtotal:", "Rs.${subtotal.toStringAsFixed(2)}"),
                      if (design.showDiscount && discount > 0) _kvRow("Discount:", "-Rs.${discount.toStringAsFixed(2)}"),
                      if (design.showTaxableAmount) _kvRow("Taxable Amount:", "Rs.${taxable.toStringAsFixed(2)}"),
                      if (_previewWithGst && design.showCgst) _kvRow("CGST:", "Rs.${cgst.toStringAsFixed(2)}"),
                      if (_previewWithGst && design.showSgst) _kvRow("SGST:", "Rs.${sgst.toStringAsFixed(2)}"),
                      if (design.showGrandTotal) ...[
                        _dashedDivider(effective58),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                          color: const Color(0xFFF8FAFC),
                          child: _kvRow(
                            "GRAND TOTAL:",
                            "Rs.${grandTotal.toStringAsFixed(2)}",
                            bold: true,
                            fontSize: (effective58 ? 11.5 : 13) * fontScale,
                          ),
                        ),
                        _dashedDivider(effective58),
                      ],

                      // Payment
                      if (design.showPaymentMode) _kvRow("Payment Mode:", "Cash", bold: true),
                      if (design.showPaidAmount) _kvRow("Paid:", "Rs.420.00"),
                      if (design.showBalanceOrChange)
                        _kvRow("Change:", "Rs.${(420.00 - grandTotal).toStringAsFixed(2)}"),

                      // Barcode
                      if (design.showBarcode) ...[
                        const SizedBox(height: 10),
                        Center(
                          child: SizedBox(
                            height: 28,
                            width: effective58 ? 156 : 204,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(34, (idx) {
                                final w = idx % 3 == 0 ? 2.4 : (idx % 2 == 0 ? 1.2 : 1.8);
                                return Container(
                                  width: w,
                                  height: 28,
                                  margin: EdgeInsets.only(right: idx % 4 == 0 ? 2.2 : 1.4),
                                  color: Colors.black87,
                                );
                              }),
                            ),
                          ),
                        ),
                        if (design.showInvoiceNumberBelowBarcode)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text("INV-20261212-0002", style: TextStyle(fontSize: 9.5 * fontScale)),
                            ),
                          ),
                      ],

                      // UPI QR
                      if (design.showUpiQr && widget.printer.printQrCode) ...[
                        const SizedBox(height: 8),
                        const Center(child: Icon(Icons.qr_code_2_rounded, size: 50, color: Colors.black87)),
                        Center(child: Text("Scan to Pay (UPI)", style: TextStyle(fontSize: 8.5 * fontScale))),
                      ],

                      // Footer
                      if (design.showThankYouMessage) ...[
                        _dashedDivider(effective58),
                        Column(
                          crossAxisAlignment: _toCrossAxis(design.footerAlignment),
                          children: [
                            Text(
                              design.thankYouMessage.trim().isNotEmpty
                                  ? design.thankYouMessage
                                  : "Thank You!\nVisit Again!",
                              textAlign: _toTextAlign(design.footerAlignment),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _widthSelectorButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary
              : (isDark ? const Color(0xFF0F172A) : PrinterUiColors.sectionBgLight),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.primary : PrinterUiColors.borderLight,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : (isDark ? Colors.white70 : PrinterUiColors.slateBody),
          ),
        ),
      ),
    );
  }

  Widget _sampleToggleChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : (isDark ? Colors.white.withValues(alpha: 0.04) : PrinterUiColors.sectionBgLight),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : PrinterUiColors.borderLight,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primaryDark : PrinterUiColors.mutedText,
          ),
        ),
      ),
    );
  }

  Widget _dashedDivider(bool is58) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        is58 ? ("-" * 32) : ("-" * 42),
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: const TextStyle(color: Colors.black54, letterSpacing: 0),
      ),
    );
  }

  Widget _kvRow(String label, String value, {bool bold = false, double? fontSize}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      fontSize: fontSize,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label, style: style, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          Text(value, style: style),
        ],
      ),
    );
  }
}
