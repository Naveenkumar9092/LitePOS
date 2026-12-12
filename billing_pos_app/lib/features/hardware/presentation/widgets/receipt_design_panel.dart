import "package:flutter/material.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../../core/theme/app_colors.dart";
import "../../models/receipt_design_model.dart";
import "printer_ui_helpers.dart";

class ReceiptDesignPanel extends StatefulWidget {
  final ReceiptDesignModel design;
  final ValueChanged<ReceiptDesignModel> onChanged;
  final VoidCallback onResetDefaults;

  const ReceiptDesignPanel({
    super.key,
    required this.design,
    required this.onChanged,
    required this.onResetDefaults,
  });

  @override
  State<ReceiptDesignPanel> createState() => _ReceiptDesignPanelState();
}

class _ReceiptDesignPanelState extends State<ReceiptDesignPanel> {
  final Set<String> _expandedSections = {"header", "invoice"};

  void _toggleSection(String key) {
    setState(() {
      if (_expandedSections.contains(key)) {
        _expandedSections.remove(key);
      } else {
        _expandedSections.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surfaceColor = isDark ? const Color(0xFF132225) : Colors.white;
    final Color borderColor = isDark ? Colors.white12 : PrinterUiColors.borderLight;
    final design = widget.design;
    final allExpanded = _expandedSections.length == 7;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionGroupHeader(
            icon: Icons.design_services_outlined,
            title: "Receipt Design",
            subtitle: "Customize visible fields & alignment across 7 collapsible groups",
            trailing: Wrap(
              spacing: 4,
              children: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (allExpanded) {
                        _expandedSections.clear();
                      } else {
                        _expandedSections.addAll({
                          "header",
                          "invoice",
                          "customer",
                          "product",
                          "summary",
                          "payment",
                          "footer",
                        });
                      }
                    });
                  },
                  child: Text(
                    allExpanded ? "Collapse All" : "Expand All",
                    style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
                TextButton(
                  onPressed: widget.onResetDefaults,
                  child: Text(
                    "Default",
                    style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 1. Header & Branding
          _buildCollapsibleSection(
            keyName: "header",
            icon: Icons.storefront_outlined,
            title: "Header & Branding",
            description: "Brand logo, store name, contact details & GST registration",
            activeSummary: "${[
              design.showListPosLogo,
              design.showShopLogo,
              design.showShopName,
              design.showShopAddress,
              design.showPhoneNumber,
              design.showGstin,
            ].where((b) => b).length}/6 active",
            isDark: isDark,
            children: [
              CompactSettingToggleRow(
                title: "Display ListPos Logo",
                description: "Show LISTPOS top header mark on printed bill",
                value: design.showListPosLogo,
                onChanged: (v) => widget.onChanged(design.copyWith(showListPosLogo: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Shop Logo",
                description: "Include outlet storefront icon in header",
                value: design.showShopLogo,
                onChanged: (v) => widget.onChanged(design.copyWith(showShopLogo: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Shop Name",
                description: "Print registered store name prominently",
                value: design.showShopName,
                onChanged: (v) => widget.onChanged(design.copyWith(showShopName: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Address",
                description: "Include shop street address when available",
                value: design.showShopAddress,
                onChanged: (v) => widget.onChanged(design.copyWith(showShopAddress: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Phone Number",
                description: "Print store contact phone when configured",
                value: design.showPhoneNumber,
                onChanged: (v) => widget.onChanged(design.copyWith(showPhoneNumber: v)),
              ),
              CompactSettingToggleRow(
                title: "Display GSTIN",
                description: "Show tax identification number in header",
                value: design.showGstin,
                onChanged: (v) => widget.onChanged(design.copyWith(showGstin: v)),
              ),
              const SizedBox(height: 10),
              Text(
                "Header Alignment",
                style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: PrinterUiColors.slateBody),
              ),
              const SizedBox(height: 6),
              _alignmentSegmented(
                value: design.headerAlignment,
                onChanged: (val) => widget.onChanged(design.copyWith(headerAlignment: val)),
                isDark: isDark,
              ),
            ],
          ),

          // 2. Invoice Information
          _buildCollapsibleSection(
            keyName: "invoice",
            icon: Icons.receipt_long_outlined,
            title: "Invoice Information",
            description: "Bill number, combined date & time, and cashier metadata",
            activeSummary: "${[
              design.showBillNumber,
              design.showDateTime,
              design.showCashierName,
            ].where((b) => b).length}/3 active",
            isDark: isDark,
            children: [
              CompactSettingToggleRow(
                title: "Display Bill Number",
                description: "Print invoice number cleanly at top",
                value: design.showBillNumber,
                onChanged: (v) => widget.onChanged(design.copyWith(showBillNumber: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Date & Time",
                description: "Combined into ONE compact field (dd-MM-yyyy hh:mm a)",
                value: design.showDateTime,
                onChanged: (v) => widget.onChanged(design.copyWith(showDateTime: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Cashier Name",
                description: "Show billing staff name on receipt",
                value: design.showCashierName,
                onChanged: (v) => widget.onChanged(design.copyWith(showCashierName: v)),
                showDivider: false,
              ),
            ],
          ),

          // 3. Customer Information
          _buildCollapsibleSection(
            keyName: "customer",
            icon: Icons.person_outline_rounded,
            title: "Customer Information",
            description: "Shown only when customer name or mobile exists on bill",
            activeSummary: "${[
              design.showCustomerName,
              design.showCustomerMobile,
            ].where((b) => b).length}/2 active",
            isDark: isDark,
            children: [
              CompactSettingToggleRow(
                title: "Display Customer Name",
                description: "Automatically hidden for empty or Walk-in sales",
                value: design.showCustomerName,
                onChanged: (v) => widget.onChanged(design.copyWith(showCustomerName: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Customer Mobile",
                description: "Automatically hidden when mobile is unavailable",
                value: design.showCustomerMobile,
                onChanged: (v) => widget.onChanged(design.copyWith(showCustomerMobile: v)),
                showDivider: false,
              ),
            ],
          ),

          // 4. Product Information
          _buildCollapsibleSection(
            keyName: "product",
            icon: Icons.inventory_2_outlined,
            title: "Product Information",
            description: "Line item columns displayed in 58mm & 80mm tables",
            activeSummary: "${[
              design.showSerialNumber,
              design.showItemName,
              design.showQuantity,
              design.showRate,
              design.showAmount,
            ].where((b) => b).length}/5 active",
            isDark: isDark,
            children: [
              CompactSettingToggleRow(
                title: "Display Serial Number",
                description: "Show line item numbering (#1, #2...)",
                value: design.showSerialNumber,
                onChanged: (v) => widget.onChanged(design.copyWith(showSerialNumber: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Item Name",
                description: "Print full item title with clean wrapping",
                value: design.showItemName,
                onChanged: (v) => widget.onChanged(design.copyWith(showItemName: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Quantity",
                description: "Show units sold right-aligned",
                value: design.showQuantity,
                onChanged: (v) => widget.onChanged(design.copyWith(showQuantity: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Rate",
                description: "Show unit selling price per item",
                value: design.showRate,
                onChanged: (v) => widget.onChanged(design.copyWith(showRate: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Amount",
                description: "Show calculated line item total right-aligned",
                value: design.showAmount,
                onChanged: (v) => widget.onChanged(design.copyWith(showAmount: v)),
                showDivider: false,
              ),
            ],
          ),

          // 5. Billing Summary
          _buildCollapsibleSection(
            keyName: "summary",
            icon: Icons.calculate_outlined,
            title: "Billing Summary",
            description: "Subtotal, discounts, GST breakdown & bold Grand Total",
            activeSummary: "${[
              design.showSubtotal,
              design.showDiscount,
              design.showTaxableAmount,
              design.showCgst,
              design.showSgst,
              design.showIgst,
              design.showGrandTotal,
            ].where((b) => b).length}/7 active",
            isDark: isDark,
            children: [
              CompactSettingToggleRow(
                title: "Display Subtotal",
                description: "Show pre-discount item total",
                value: design.showSubtotal,
                onChanged: (v) => widget.onChanged(design.copyWith(showSubtotal: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Discount",
                description: "Shown only when a discount is applied",
                value: design.showDiscount,
                onChanged: (v) => widget.onChanged(design.copyWith(showDiscount: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Taxable Amount",
                description: "Show net taxable value before tax",
                value: design.showTaxableAmount,
                onChanged: (v) => widget.onChanged(design.copyWith(showTaxableAmount: v)),
              ),
              CompactSettingToggleRow(
                title: "Display CGST",
                description: "Show Central GST share on intra-state bills",
                value: design.showCgst,
                onChanged: (v) => widget.onChanged(design.copyWith(showCgst: v)),
              ),
              CompactSettingToggleRow(
                title: "Display SGST",
                description: "Show State GST share on intra-state bills",
                value: design.showSgst,
                onChanged: (v) => widget.onChanged(design.copyWith(showSgst: v)),
              ),
              CompactSettingToggleRow(
                title: "Display IGST",
                description: "Show Integrated GST when applicable",
                value: design.showIgst,
                onChanged: (v) => widget.onChanged(design.copyWith(showIgst: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Grand Total",
                description: "Highlight final payable invoice total",
                value: design.showGrandTotal,
                onChanged: (v) => widget.onChanged(design.copyWith(showGrandTotal: v)),
                showDivider: false,
              ),
            ],
          ),

          // 6. Payment Information
          _buildCollapsibleSection(
            keyName: "payment",
            icon: Icons.payments_outlined,
            title: "Payment Information",
            description: "Payment mode, paid amount, change due & UPI QR code",
            activeSummary: "${[
              design.showPaymentMode,
              design.showPaidAmount,
              design.showBalanceOrChange,
              design.showUpiQr,
            ].where((b) => b).length}/4 active",
            isDark: isDark,
            children: [
              CompactSettingToggleRow(
                title: "Display Payment Mode",
                description: "Show Cash, UPI, Card, or Split breakdown",
                value: design.showPaymentMode,
                onChanged: (v) => widget.onChanged(design.copyWith(showPaymentMode: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Paid Amount",
                description: "Print total amount tendered by customer",
                value: design.showPaidAmount,
                onChanged: (v) => widget.onChanged(design.copyWith(showPaidAmount: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Balance / Change Amount",
                description: "Shown only when change or balance is non-zero",
                value: design.showBalanceOrChange,
                onChanged: (v) => widget.onChanged(design.copyWith(showBalanceOrChange: v)),
              ),
              CompactSettingToggleRow(
                title: "Display UPI QR Code",
                description: "Render dynamic UPI payment QR when merchant ID exists",
                value: design.showUpiQr,
                onChanged: (v) => widget.onChanged(design.copyWith(showUpiQr: v)),
                showDivider: false,
              ),
            ],
          ),

          // 7. Barcode & Footer
          _buildCollapsibleSection(
            keyName: "footer",
            icon: Icons.qr_code_2_outlined,
            title: "Barcode & Footer",
            description: "Invoice Code-128 barcode, greeting note & footer alignment",
            activeSummary: "${[
              design.showBarcode,
              design.showInvoiceNumberBelowBarcode,
              design.showThankYouMessage,
            ].where((b) => b).length}/3 active",
            isDark: isDark,
            isLast: true,
            children: [
              CompactSettingToggleRow(
                title: "Display Barcode",
                description: "Print dynamic Code-128 barcode at bottom",
                value: design.showBarcode,
                onChanged: (v) => widget.onChanged(design.copyWith(showBarcode: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Invoice Number below Barcode",
                description: "Show human-readable invoice code beneath bars",
                value: design.showInvoiceNumberBelowBarcode,
                onChanged: (v) => widget.onChanged(design.copyWith(showInvoiceNumberBelowBarcode: v)),
              ),
              CompactSettingToggleRow(
                title: "Display Thank You Message",
                description: "Print closing customer greeting below divider",
                value: design.showThankYouMessage,
                onChanged: (v) => widget.onChanged(design.copyWith(showThankYouMessage: v)),
                showDivider: false,
              ),
              const SizedBox(height: 10),
              Text(
                "Custom Thank You Message",
                style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: PrinterUiColors.slateBody),
              ),
              const SizedBox(height: 6),
              TextFormField(
                key: ValueKey("thankyou_${design.thankYouMessage.hashCode}"),
                initialValue: design.thankYouMessage,
                maxLines: 2,
                style: GoogleFonts.dmSans(fontSize: 13),
                decoration: InputDecoration(
                  hintText: "Thank You!\nVisit Again!",
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: isDark ? Colors.white24 : PrinterUiColors.borderLight),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: isDark ? Colors.white24 : PrinterUiColors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                  ),
                ),
                onChanged: (val) => widget.onChanged(design.copyWith(thankYouMessage: val)),
              ),
              const SizedBox(height: 12),
              Text(
                "Footer Alignment",
                style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: PrinterUiColors.slateBody),
              ),
              const SizedBox(height: 6),
              _alignmentSegmented(
                value: design.footerAlignment,
                onChanged: (val) => widget.onChanged(design.copyWith(footerAlignment: val)),
                isDark: isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCollapsibleSection({
    required String keyName,
    required IconData icon,
    required String title,
    required String description,
    required String activeSummary,
    required bool isDark,
    required List<Widget> children,
    bool isLast = false,
  }) {
    final isExpanded = _expandedSections.contains(keyName);
    final Color borderColor = isDark ? Colors.white12 : PrinterUiColors.borderLight;

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Container(
        decoration: BoxDecoration(
          color: isExpanded
              ? (isDark ? const Color(0xFF0F172A).withValues(alpha: 0.45) : PrinterUiColors.sectionBgLight)
              : (isDark ? Colors.white.withValues(alpha: 0.02) : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isExpanded ? AppColors.primary.withValues(alpha: 0.35) : borderColor,
          ),
        ),
        child: Column(
          children: [
            InkWell(
              onTap: () => _toggleSection(keyName),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: isExpanded ? AppColors.primaryDark : PrinterUiColors.mutedText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : PrinterUiColors.navyHeading,
                            ),
                          ),
                          Text(
                            description,
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : PrinterUiColors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isExpanded
                            ? AppColors.primary.withValues(alpha: 0.14)
                            : (isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        activeSummary,
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isExpanded ? AppColors.primaryDark : PrinterUiColors.mutedText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: PrinterUiColors.mutedText,
                    ),
                  ],
                ),
              ),
            ),
            if (isExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(height: 1, color: borderColor),
                    const SizedBox(height: 6),
                    ...children,
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _alignmentSegmented({
    required ReceiptAlignment value,
    required ValueChanged<ReceiptAlignment> onChanged,
    required bool isDark,
  }) {
    return Row(
      children: ReceiptAlignment.values.map((align) {
        final selected = value == align;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: align == ReceiptAlignment.right ? 0 : 6),
            child: InkWell(
              onTap: () => onChanged(align),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.14)
                      : (isDark ? const Color(0xFF0F172A) : Colors.white),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? AppColors.primary : PrinterUiColors.borderLight,
                  ),
                ),
                child: Text(
                  align.label,
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.primaryDark : PrinterUiColors.slateBody,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
