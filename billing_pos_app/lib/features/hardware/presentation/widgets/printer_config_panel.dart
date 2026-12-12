import "package:flutter/material.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../../core/theme/app_colors.dart";
import "../../models/discovered_printer_model.dart";
import "../../models/printer_model.dart";
import "../../models/receipt_design_model.dart";
import "printer_ui_helpers.dart";

class PrinterConfigPanel extends StatelessWidget {
  final List<PrinterConfigurationModel> printers;
  final PrinterConfigurationModel draftPrinter;
  final ReceiptDesignModel draftDesign;
  final List<DiscoveredPrinterModel> discoveredPrinters;
  final bool isScanning;
  final bool? isPrinterOnline;
  final String? printerStatusMessage;
  final ValueChanged<PrinterConfigurationModel> onSelectExistingPrinter;
  final VoidCallback onNewPrinter;
  final ValueChanged<PrinterConfigurationModel> onPrinterChanged;
  final ValueChanged<ReceiptDesignModel> onDesignChanged;
  final Future<void> Function(PrinterConnectionType type) onScanPrinters;

  const PrinterConfigPanel({
    super.key,
    required this.printers,
    required this.draftPrinter,
    required this.draftDesign,
    required this.discoveredPrinters,
    required this.isScanning,
    required this.isPrinterOnline,
    required this.printerStatusMessage,
    required this.onSelectExistingPrinter,
    required this.onNewPrinter,
    required this.onPrinterChanged,
    required this.onDesignChanged,
    required this.onScanPrinters,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surfaceColor = isDark ? const Color(0xFF132225) : Colors.white;
    final Color borderColor = isDark ? Colors.white12 : PrinterUiColors.borderLight;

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
          // SECTION A: Printer Information
          SectionGroupHeader(
            icon: Icons.print_outlined,
            title: "Printer Information",
            subtitle: "Select saved profile, hardware connection & device port",
            trailing: TextButton.icon(
              onPressed: onNewPrinter,
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(
                "New Printer",
                style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (printers.isNotEmpty) ...[
            _fieldLabel("Saved Printer Profile", isDark),
            const SizedBox(height: 6),
            DropdownButtonFormField<int>(
              initialValue: printers.any((p) => p.id == draftPrinter.id) ? draftPrinter.id : null,
              decoration: printerInputDecoration(hint: "Select saved profile", isDark: isDark),
              isExpanded: true,
              items: printers
                  .map(
                    (p) => DropdownMenuItem<int>(
                      value: p.id,
                      child: Text(
                        "${p.printerName} • ${p.is58mm ? '58mm' : '80mm'}${p.isDefault ? ' (Default)' : ''}",
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(fontSize: 13),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (id) {
                if (id == null) return;
                onSelectExistingPrinter(printers.firstWhere((p) => p.id == id));
              },
            ),
            const SizedBox(height: 14),
          ],

          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 420;
              final nameField = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Printer Name *", isDark),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: ValueKey("name_${draftPrinter.id}"),
                    initialValue: draftPrinter.printerName,
                    style: GoogleFonts.dmSans(fontSize: 13.5),
                    decoration: printerInputDecoration(hint: "e.g. LS Counter Printer", isDark: isDark),
                    onChanged: (val) => onPrinterChanged(draftPrinter.copyWith(printerName: val)),
                  ),
                ],
              );
              final modelField = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Printer Model", isDark),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: ValueKey("model_${draftPrinter.id}"),
                    initialValue: draftPrinter.printerModel ?? "",
                    style: GoogleFonts.dmSans(fontSize: 13.5),
                    decoration: printerInputDecoration(hint: "e.g. PMN-1.5-EC2518", isDark: isDark),
                    onChanged: (val) => onPrinterChanged(draftPrinter.copyWith(printerModel: val.trim())),
                  ),
                ],
              );
              if (twoCols) {
                return Row(
                  children: [
                    Expanded(child: nameField),
                    const SizedBox(width: 12),
                    Expanded(child: modelField),
                  ],
                );
              }
              return Column(
                children: [nameField, const SizedBox(height: 12), modelField],
              );
            },
          ),
          const SizedBox(height: 14),

          _fieldLabel("Connection Type", isDark),
          const SizedBox(height: 6),
          Row(
            children: [
              _connectionTypeChip(
                label: "Bluetooth",
                icon: Icons.bluetooth_rounded,
                selected: draftPrinter.connectionType == PrinterConnectionType.bluetooth,
                onTap: () => onPrinterChanged(draftPrinter.copyWith(connectionType: PrinterConnectionType.bluetooth)),
                isDark: isDark,
              ),
              const SizedBox(width: 8),
              _connectionTypeChip(
                label: "USB",
                icon: Icons.usb_rounded,
                selected: draftPrinter.connectionType == PrinterConnectionType.usb,
                onTap: () => onPrinterChanged(draftPrinter.copyWith(connectionType: PrinterConnectionType.usb)),
                isDark: isDark,
              ),
              const SizedBox(width: 8),
              _connectionTypeChip(
                label: "LAN / Network",
                icon: Icons.lan_outlined,
                selected: draftPrinter.connectionType == PrinterConnectionType.network,
                onTap: () => onPrinterChanged(draftPrinter.copyWith(connectionType: PrinterConnectionType.network)),
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (draftPrinter.connectionType == PrinterConnectionType.bluetooth) ...[
            _fieldLabel("Bluetooth MAC / COM Bridge", isDark),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey("bt_${draftPrinter.id}_${draftPrinter.bluetoothMacAddress}"),
                    initialValue: draftPrinter.bluetoothMacAddress ?? "",
                    style: GoogleFonts.dmSans(fontSize: 13.5),
                    decoration: printerInputDecoration(hint: "66:32:35:57:B0:8D", isDark: isDark),
                    onChanged: (val) => onPrinterChanged(draftPrinter.copyWith(bluetoothMacAddress: val.trim())),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: isScanning ? null : () => onScanPrinters(PrinterConnectionType.bluetooth),
                    icon: isScanning
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.bluetooth_searching_rounded, size: 16),
                    label: Text("Scan", style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (draftPrinter.connectionType == PrinterConnectionType.usb) ...[
            _fieldLabel("USB Device Identifier", isDark),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey("usb_${draftPrinter.id}_${draftPrinter.usbDeviceName}"),
                    initialValue: draftPrinter.usbDeviceName ?? "",
                    style: GoogleFonts.dmSans(fontSize: 13.5),
                    decoration: printerInputDecoration(hint: "USB001 / VID:PID", isDark: isDark),
                    onChanged: (val) => onPrinterChanged(draftPrinter.copyWith(usbDeviceName: val.trim())),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: isScanning ? null : () => onScanPrinters(PrinterConnectionType.usb),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text("Scan", style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600)),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel("LAN IP Address", isDark),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: ValueKey("ip_${draftPrinter.id}_${draftPrinter.ipAddress}"),
                        initialValue: draftPrinter.ipAddress ?? "192.168.1.100",
                        style: GoogleFonts.dmSans(fontSize: 13.5),
                        decoration: printerInputDecoration(hint: "192.168.1.100", isDark: isDark),
                        onChanged: (val) => onPrinterChanged(draftPrinter.copyWith(ipAddress: val.trim())),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel("Port", isDark),
                      const SizedBox(height: 6),
                      TextFormField(
                        key: ValueKey("port_${draftPrinter.id}"),
                        initialValue: "${draftPrinter.port}",
                        keyboardType: TextInputType.number,
                        style: GoogleFonts.dmSans(fontSize: 13.5),
                        decoration: printerInputDecoration(hint: "9100", isDark: isDark),
                        onChanged: (val) {
                          final p = int.tryParse(val.trim()) ?? 9100;
                          onPrinterChanged(draftPrinter.copyWith(port: p));
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: SizedBox(
                    height: 42,
                    child: OutlinedButton.icon(
                      onPressed: isScanning ? null : () => onScanPrinters(PrinterConnectionType.network),
                      icon: const Icon(Icons.radar_rounded, size: 16),
                      label: Text("Scan", style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w600)),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (discoveredPrinters.isNotEmpty) ...[
            const SizedBox(height: 12),
            _fieldLabel("Select Available Printer", isDark),
            const SizedBox(height: 6),
            DropdownButtonFormField<DiscoveredPrinterModel>(
              decoration: printerInputDecoration(hint: "Pick discovered device", isDark: isDark),
              isExpanded: true,
              items: discoveredPrinters
                  .map(
                    (d) => DropdownMenuItem<DiscoveredPrinterModel>(
                      value: d,
                      child: Text("${d.name} (${d.address})", overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 13)),
                    ),
                  )
                  .toList(),
              onChanged: (selected) {
                if (selected == null) return;
                if (selected.connectionType == PrinterConnectionType.bluetooth) {
                  onPrinterChanged(draftPrinter.copyWith(
                    printerName: selected.name,
                    connectionType: PrinterConnectionType.bluetooth,
                    bluetoothMacAddress: selected.address,
                  ));
                } else if (selected.connectionType == PrinterConnectionType.usb) {
                  onPrinterChanged(draftPrinter.copyWith(
                    printerName: selected.name,
                    connectionType: PrinterConnectionType.usb,
                    usbDeviceName: selected.address,
                  ));
                } else {
                  onPrinterChanged(draftPrinter.copyWith(
                    printerName: selected.name,
                    connectionType: PrinterConnectionType.network,
                    ipAddress: selected.address,
                  ));
                }
              },
            ),
          ],

          const SizedBox(height: 12),
          // Status Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isPrinterOnline == true
                  ? const Color(0xFFECFDF5)
                  : isPrinterOnline == false
                      ? const Color(0xFFFEF2F2)
                      : (isDark ? Colors.white.withValues(alpha: 0.04) : PrinterUiColors.sectionBgLight),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isPrinterOnline == true
                    ? const Color(0xFFA7F3D0)
                    : isPrinterOnline == false
                        ? const Color(0xFFFECACA)
                        : borderColor,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isPrinterOnline == true
                      ? Icons.check_circle_rounded
                      : isPrinterOnline == false
                          ? Icons.error_outline_rounded
                          : Icons.sensors_rounded,
                  size: 17,
                  color: isPrinterOnline == true
                      ? AppColors.success
                      : isPrinterOnline == false
                          ? AppColors.error
                          : PrinterUiColors.mutedText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    printerStatusMessage ??
                        "Device configured via ${draftPrinter.connectionType.name.toUpperCase()}. Click Test Connection to verify link.",
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isPrinterOnline == true
                          ? AppColors.success
                          : isPrinterOnline == false
                              ? AppColors.error
                              : (isDark ? Colors.white70 : PrinterUiColors.slateBody),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 32),

          // SECTION B: Paper Configuration
          const SectionGroupHeader(
            icon: Icons.straighten_rounded,
            title: "Paper Configuration",
            subtitle: "Thermal roll width, column width, print density & typography",
          ),
          const SizedBox(height: 14),

          _fieldLabel("Paper Width", isDark),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _paperWidthCard(
                  title: "58mm",
                  subtitle: "32 Columns • Portable / BT",
                  selected: draftPrinter.paperSize == PrinterPaperSize.mm58,
                  onTap: () => onPrinterChanged(
                    draftPrinter.copyWith(
                      paperSize: PrinterPaperSize.mm58,
                      characterColumns: 32,
                    ),
                  ),
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _paperWidthCard(
                  title: "80mm",
                  subtitle: "48 Columns • Counter POS",
                  selected: draftPrinter.paperSize == PrinterPaperSize.mm80,
                  onTap: () => onPrinterChanged(
                    draftPrinter.copyWith(
                      paperSize: PrinterPaperSize.mm80,
                      characterColumns: 48,
                    ),
                  ),
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 380;
              final columnsControl = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Character Columns", isDark),
                  const SizedBox(height: 6),
                  Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          onPressed: draftPrinter.characterColumns > 24
                              ? () => onPrinterChanged(
                                    draftPrinter.copyWith(characterColumns: draftPrinter.characterColumns - 1),
                                  )
                              : null,
                          icon: const Icon(Icons.remove_rounded, size: 17),
                          visualDensity: VisualDensity.compact,
                        ),
                        Text(
                          "${draftPrinter.effectiveColumns} col",
                          style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          onPressed: draftPrinter.characterColumns < 64
                              ? () => onPrinterChanged(
                                    draftPrinter.copyWith(characterColumns: draftPrinter.characterColumns + 1),
                                  )
                              : null,
                          icon: const Icon(Icons.add_rounded, size: 17),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final densityControl = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Print Density", isDark),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: draftPrinter.printDensity.clamp(1, 3),
                    decoration: printerInputDecoration(hint: "Select Density", isDark: isDark),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text("1 - Light", overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 2, child: Text("2 - Normal", overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 3, child: Text("3 - Dark", overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val != null) onPrinterChanged(draftPrinter.copyWith(printDensity: val));
                    },
                  ),
                ],
              );

              final fontSizeControl = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Font Size", isDark),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<PrinterFontSize>(
                    isExpanded: true,
                    initialValue: draftPrinter.fontSize,
                    decoration: printerInputDecoration(hint: "Font Size", isDark: isDark),
                    items: const [
                      DropdownMenuItem(value: PrinterFontSize.small, child: Text("Small", overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: PrinterFontSize.normal, child: Text("Normal", overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: PrinterFontSize.large, child: Text("Large", overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (val) {
                      if (val != null) onPrinterChanged(draftPrinter.copyWith(fontSize: val));
                    },
                  ),
                ],
              );

              final alignmentControl = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel("Print Alignment", isDark),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<ReceiptAlignment>(
                    isExpanded: true,
                    initialValue: draftPrinter.printAlignment,
                    decoration: printerInputDecoration(hint: "Alignment", isDark: isDark),
                    items: ReceiptAlignment.values
                        .map((a) => DropdownMenuItem(value: a, child: Text(a.label, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        onPrinterChanged(draftPrinter.copyWith(printAlignment: val));
                        onDesignChanged(draftDesign.copyWith(
                          headerAlignment: val,
                          footerAlignment: val,
                        ));
                      }
                    },
                  ),
                ],
              );

              if (twoCols) {
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: columnsControl),
                        const SizedBox(width: 12),
                        Expanded(child: densityControl),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: fontSizeControl),
                        const SizedBox(width: 12),
                        Expanded(child: alignmentControl),
                      ],
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  columnsControl,
                  const SizedBox(height: 12),
                  densityControl,
                  const SizedBox(height: 12),
                  fontSizeControl,
                  const SizedBox(height: 12),
                  alignmentControl,
                ],
              );
            },
          ),

          const Divider(height: 32),

          // SECTION C: Printing Options
          const SectionGroupHeader(
            icon: Icons.tune_rounded,
            title: "Printing Options",
            subtitle: "Hardware commands & essential receipt toggles",
          ),
          const SizedBox(height: 8),

          CompactSettingToggleRow(
            title: "Auto Cut Receipt",
            description: "Automatically cut thermal paper at the end of each bill",
            value: draftPrinter.autoCutReceipt,
            onChanged: (v) => onPrinterChanged(draftPrinter.copyWith(autoCutReceipt: v)),
          ),
          CompactSettingToggleRow(
            title: "Open Cash Drawer",
            description: "Send RJ11 kick pulse when cash payment is completed",
            value: draftPrinter.openCashDrawer,
            onChanged: (v) => onPrinterChanged(draftPrinter.copyWith(openCashDrawer: v)),
          ),
          CompactSettingToggleRow(
            title: "Print Shop Logo",
            description: "Include business brand mark in receipt header",
            value: draftDesign.showShopLogo,
            onChanged: (v) {
              onPrinterChanged(draftPrinter.copyWith(printLogo: v));
              onDesignChanged(draftDesign.copyWith(showShopLogo: v));
            },
          ),
          CompactSettingToggleRow(
            title: "Print GSTIN",
            description: "Print tax registration number below store details",
            value: draftDesign.showGstin,
            onChanged: (v) => onDesignChanged(draftDesign.copyWith(showGstin: v)),
          ),
          CompactSettingToggleRow(
            title: "Print Barcode",
            description: "Add scannable Code-128 invoice barcode at the bottom",
            value: draftDesign.showBarcode,
            onChanged: (v) => onDesignChanged(draftDesign.copyWith(showBarcode: v)),
          ),
          CompactSettingToggleRow(
            title: "Print Customer Details",
            description: "Display customer name and mobile when attached to bill",
            value: draftDesign.showCustomerName || draftDesign.showCustomerMobile,
            onChanged: (v) => onDesignChanged(draftDesign.copyWith(
              showCustomerName: v,
              showCustomerMobile: v,
            )),
          ),
          CompactSettingToggleRow(
            title: "Print Cashier Name",
            description: "Show active billing staff name in invoice header",
            value: draftDesign.showCashierName,
            onChanged: (v) => onDesignChanged(draftDesign.copyWith(showCashierName: v)),
          ),
          CompactSettingToggleRow(
            title: "Set as Default Active Printer",
            description: "Use this printer automatically for POS counter checkouts",
            value: draftPrinter.isDefault,
            onChanged: (v) => onPrinterChanged(draftPrinter.copyWith(isDefault: v)),
            showDivider: false,
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String label, bool isDark) {
    return Text(
      label,
      style: GoogleFonts.dmSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: isDark ? Colors.white.withValues(alpha: 0.88) : PrinterUiColors.slateBody,
      ),
    );
  }

  Widget _connectionTypeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: 0.12)
                : (isDark ? const Color(0xFF0F172A) : PrinterUiColors.sectionBgLight),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? AppColors.primary : (isDark ? Colors.white12 : PrinterUiColors.borderLight),
              width: selected ? 1.5 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? AppColors.primaryDark : PrinterUiColors.mutedText,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? (isDark ? Colors.white : AppColors.primaryDark)
                        : (isDark ? Colors.white70 : PrinterUiColors.slateBody),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _paperWidthCard({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.10)
              : (isDark ? const Color(0xFF0F172A) : PrinterUiColors.sectionBgLight),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primary : (isDark ? Colors.white12 : PrinterUiColors.borderLight),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 18,
              color: selected ? AppColors.primaryDark : PrinterUiColors.mutedText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.dmSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? (isDark ? Colors.white : AppColors.primaryDark)
                          : (isDark ? Colors.white : PrinterUiColors.navyHeading),
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                      fontSize: 11.5,
                      color: isDark ? Colors.white60 : PrinterUiColors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
