import "package:flutter/material.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../../core/theme/app_colors.dart";
import "../../models/printer_model.dart";
import "printer_ui_helpers.dart";

/// Dedicated clean Test Print & Connection Diagnostics section (Section 9).
class TestPrintPanel extends StatelessWidget {
  final PrinterConfigurationModel printer;
  final bool? isPrinterOnline;
  final String? statusMessage;
  final String? lastActionResult;
  final bool? lastActionSuccess;
  final bool isBusy;
  final Future<void> Function() onTestConnection;
  final Future<void> Function() onPrintTestReceipt;
  final Future<void> Function() onPrintSampleReceipt;

  const TestPrintPanel({
    super.key,
    required this.printer,
    required this.isPrinterOnline,
    required this.statusMessage,
    required this.lastActionResult,
    required this.lastActionSuccess,
    required this.isBusy,
    required this.onTestConnection,
    required this.onPrintTestReceipt,
    required this.onPrintSampleReceipt,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surfaceColor = isDark ? const Color(0xFF132225) : Colors.white;
    final Color borderColor = isDark ? Colors.white12 : PrinterUiColors.borderLight;

    final statusLabel = isPrinterOnline == true
        ? "Connected"
        : isPrinterOnline == false
            ? "Disconnected"
            : "Not Tested";
    final statusColor = isPrinterOnline == true
        ? AppColors.success
        : isPrinterOnline == false
            ? AppColors.error
            : PrinterUiColors.mutedText;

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
          const SectionGroupHeader(
            icon: Icons.print_outlined,
            title: "Printer Test & Diagnostics",
            subtitle: "Verify live printer reachability and confirm physical test receipt output",
          ),
          const SizedBox(height: 16),

          // Summary Diagnostics Grid
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : PrinterUiColors.sectionBgLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                _diagRow("Selected Printer", printer.printerName.isNotEmpty ? printer.printerName : "Unnamed Printer", isDark),
                const SizedBox(height: 10),
                _diagRow("Connection Type", _connectionLabel(printer), isDark),
                const SizedBox(height: 10),
                _diagRow(
                  "Paper Width",
                  printer.is58mm
                      ? "58mm (${printer.effectiveColumns} Columns)"
                      : "80mm (${printer.effectiveColumns} Columns)",
                  isDark,
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Connection Status",
                      style: GoogleFonts.dmSans(fontSize: 13, color: PrinterUiColors.mutedText),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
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
                            statusLabel,
                            style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w700, color: statusColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Action Buttons
          LayoutBuilder(
            builder: (context, constraints) {
              final stackButtons = constraints.maxWidth < 460;
              final btnConn = SizedBox(
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: isBusy ? null : onTestConnection,
                  icon: const Icon(Icons.sensors_rounded, size: 17),
                  label: Text("Test Connection", style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              );
              final btnTestReceipt = SizedBox(
                height: 42,
                child: ElevatedButton.icon(
                  onPressed: isBusy ? null : onPrintTestReceipt,
                  icon: isBusy
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.print_rounded, size: 17),
                  label: Text("Print Test Receipt", style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              );
              final btnSampleReceipt = SizedBox(
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: isBusy ? null : onPrintSampleReceipt,
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: Text("Print Sample Receipt", style: GoogleFonts.dmSans(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              );

              if (stackButtons) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    btnConn,
                    const SizedBox(height: 10),
                    btnTestReceipt,
                    const SizedBox(height: 10),
                    btnSampleReceipt,
                  ],
                );
              }
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [btnConn, btnTestReceipt, btnSampleReceipt],
              );
            },
          ),

          if (lastActionResult != null || statusMessage != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: lastActionSuccess == true
                    ? const Color(0xFFECFDF5)
                    : lastActionSuccess == false
                        ? const Color(0xFFFEF2F2)
                        : (isDark ? Colors.white.withValues(alpha: 0.04) : PrinterUiColors.sectionBgLight),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: lastActionSuccess == true
                      ? const Color(0xFFA7F3D0)
                      : lastActionSuccess == false
                          ? const Color(0xFFFECACA)
                          : borderColor,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    lastActionSuccess == true
                        ? Icons.check_circle_rounded
                        : lastActionSuccess == false
                            ? Icons.warning_amber_rounded
                            : Icons.info_outline_rounded,
                    size: 18,
                    color: lastActionSuccess == true
                        ? AppColors.success
                        : lastActionSuccess == false
                            ? AppColors.error
                            : PrinterUiColors.mutedText,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      lastActionResult ?? statusMessage ?? "",
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: lastActionSuccess == true
                            ? AppColors.success
                            : lastActionSuccess == false
                                ? AppColors.error
                                : (isDark ? Colors.white70 : PrinterUiColors.slateBody),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _connectionLabel(PrinterConfigurationModel p) {
    switch (p.connectionType) {
      case PrinterConnectionType.bluetooth:
        final mac = p.bluetoothMacAddress?.trim() ?? "";
        return mac.isNotEmpty ? "Bluetooth ($mac)" : "Bluetooth";
      case PrinterConnectionType.usb:
        final usb = p.usbDeviceName?.trim() ?? "";
        return usb.isNotEmpty ? "USB ($usb)" : "USB";
      case PrinterConnectionType.network:
        final ip = p.ipAddress?.trim() ?? "";
        return ip.isNotEmpty ? "LAN / Network ($ip:${p.port})" : "LAN / Network";
    }
  }

  Widget _diagRow(String label, String value, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.dmSans(fontSize: 13, color: PrinterUiColors.mutedText),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : PrinterUiColors.navyHeading,
            ),
          ),
        ),
      ],
    );
  }
}
