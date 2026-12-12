import "dart:convert";
import "dart:typed_data";
import "../models/discovered_printer_model.dart";
import "../models/printer_model.dart";
import "../models/receipt_design_model.dart";

/// Pure Dart ESC/POS byte builder for thermal receipt printers (80mm & 58mm).
/// Supports cross-platform execution on Windows, Android, iOS without native driver lock-in.
class EscPosGenerator {
  // ESC/POS Command Byte Constants
  static const int esc = 0x1B;
  static const int gs = 0x1D;
  static const int fs = 0x1C;
  static const int lf = 0x0A;

  // Initialise
  static final Uint8List initialize = Uint8List.fromList([esc, 0x40]);

  // Alignment
  static final Uint8List alignLeft = Uint8List.fromList([esc, 0x61, 0x00]);
  static final Uint8List alignCenter = Uint8List.fromList([esc, 0x61, 0x01]);
  static final Uint8List alignRight = Uint8List.fromList([esc, 0x61, 0x02]);

  // Character Sizes
  static final Uint8List textNormal = Uint8List.fromList([gs, 0x21, 0x00]);
  static final Uint8List textDoubleWidth = Uint8List.fromList([gs, 0x21, 0x10]);
  static final Uint8List textDoubleHeight = Uint8List.fromList([gs, 0x21, 0x01]);
  static final Uint8List textDoubleSize = Uint8List.fromList([gs, 0x21, 0x11]);

  // Text Formats
  static final Uint8List boldOn = Uint8List.fromList([esc, 0x45, 0x01]);
  static final Uint8List boldOff = Uint8List.fromList([esc, 0x45, 0x00]);
  static final Uint8List underlineOn = Uint8List.fromList([esc, 0x2D, 0x01]);
  static final Uint8List underlineOff = Uint8List.fromList([esc, 0x2D, 0x00]);

  // Hardware Controls
  static final Uint8List paperCutFull = Uint8List.fromList([gs, 0x56, 0x41, 0x00]);
  static final Uint8List paperCutPartial = Uint8List.fromList([gs, 0x56, 0x42, 0x00]);
  static final Uint8List openCashDrawer = Uint8List.fromList([esc, 0x70, 0x00, 0x19, 0xFA]);

  final BytesBuilder _builder = BytesBuilder();
  final int columns;
  final PrinterPaperSize paperSize;

  EscPosGenerator({
    this.columns = 48,
    this.paperSize = PrinterPaperSize.mm80,
  }) {
    reset();
  }

  factory EscPosGenerator.fromModel(PrinterConfigurationModel config) {
    final effectiveCols = config.characterColumns > 0
        ? config.characterColumns
        : (config.paperSize == PrinterPaperSize.mm58 ? 32 : 48);
    return EscPosGenerator(
      columns: effectiveCols,
      paperSize: config.paperSize,
    );
  }

  EscPosGenerator reset() {
    _builder.add(initialize);
    return this;
  }

  EscPosGenerator center() {
    _builder.add(alignCenter);
    return this;
  }

  EscPosGenerator left() {
    _builder.add(alignLeft);
    return this;
  }

  EscPosGenerator right() {
    _builder.add(alignRight);
    return this;
  }

  EscPosGenerator bold(bool enable) {
    _builder.add(enable ? boldOn : boldOff);
    return this;
  }

  EscPosGenerator doubleSize(bool enable) {
    _builder.add(enable ? textDoubleSize : textNormal);
    return this;
  }

  EscPosGenerator doubleHeight(bool enable) {
    _builder.add(enable ? textDoubleHeight : textNormal);
    return this;
  }

  EscPosGenerator text(
    String text, {
    bool bold = false,
    bool doubleSize = false,
    bool doubleHeight = false,
  }) {
    if (bold) _builder.add(boldOn);
    if (doubleSize) {
      _builder.add(textDoubleSize);
    } else if (doubleHeight) {
      _builder.add(textDoubleHeight);
    }

    _builder.add(latin1.encode(text));

    if (doubleSize || doubleHeight) _builder.add(textNormal);
    if (bold) _builder.add(boldOff);
    return this;
  }

  EscPosGenerator textLine(
    String text, {
    bool bold = false,
    bool doubleSize = false,
    bool doubleHeight = false,
  }) {
    this.text(text, bold: bold, doubleSize: doubleSize, doubleHeight: doubleHeight);
    _builder.addByte(lf);
    return this;
  }

  /// Word-wraps [text] cleanly into lines no wider than [maxWidth].
  static List<String> wrapText(String text, int maxWidth) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return [];
    final safeWidth = maxWidth < 8 ? 8 : maxWidth;
    final words = trimmed.split(RegExp(r"\s+"));
    final lines = <String>[];
    var current = "";

    for (final word in words) {
      if (word.length > safeWidth) {
        if (current.isNotEmpty) {
          lines.add(current);
          current = "";
        }
        for (int i = 0; i < word.length; i += safeWidth) {
          final end = (i + safeWidth < word.length) ? i + safeWidth : word.length;
          lines.add(word.substring(i, end));
        }
      } else if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= safeWidth) {
        current = "$current $word";
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) {
      lines.add(current);
    }
    return lines;
  }

  EscPosGenerator wrappedTextLines(
    String text, {
    int? maxWidth,
    bool bold = false,
    bool doubleHeight = false,
  }) {
    for (final line in wrapText(text, maxWidth ?? columns)) {
      textLine(line, bold: bold, doubleHeight: doubleHeight);
    }
    return this;
  }

  EscPosGenerator feed([int lines = 1]) {
    for (int i = 0; i < lines; i++) {
      _builder.addByte(lf);
    }
    return this;
  }

  EscPosGenerator divider([String char = "-"]) {
    final line = char * columns;
    textLine(line);
    return this;
  }

  EscPosGenerator doubleDivider() {
    return divider("=");
  }

  EscPosGenerator row(
    String leftText,
    String rightText, {
    bool bold = false,
    bool doubleHeight = false,
  }) {
    final available = columns - leftText.length - rightText.length;
    if (available >= 1) {
      final padded = "$leftText${' ' * available}$rightText";
      textLine(padded, bold: bold, doubleHeight: doubleHeight);
    } else if (rightText.isEmpty) {
      wrappedTextLines(leftText, bold: bold, doubleHeight: doubleHeight);
    } else {
      final wrappedLeft = wrapText(leftText, columns);
      for (int i = 0; i < wrappedLeft.length - 1; i++) {
        textLine(wrappedLeft[i], bold: bold, doubleHeight: doubleHeight);
      }
      final lastLeft = wrappedLeft.isNotEmpty ? wrappedLeft.last : "";
      final rem = columns - lastLeft.length - rightText.length;
      if (rem >= 1) {
        textLine("$lastLeft${' ' * rem}$rightText", bold: bold, doubleHeight: doubleHeight);
      } else {
        if (lastLeft.isNotEmpty) {
          textLine(lastLeft, bold: bold, doubleHeight: doubleHeight);
        }
        textLine(rightText.padLeft(columns), bold: bold, doubleHeight: doubleHeight);
      }
    }
    return this;
  }

  EscPosGenerator table3Col(String col1, String col2, String col3, {List<int>? ratios}) {
    final r1 = ratios != null && ratios.length == 3 ? ratios[0] : (columns == 32 ? 14 : 22);
    final r2 = ratios != null && ratios.length == 3 ? ratios[1] : (columns == 32 ? 8 : 12);
    final r3 = columns - r1 - r2;

    final c1 = col1.padRight(r1).substring(0, r1);
    final c2 = col2.padRight(r2).substring(0, r2);
    final c3 = col3.padLeft(r3).substring(0, r3);

    textLine("$c1$c2$c3");
    return this;
  }

  EscPosGenerator table4Col(String col1, String col2, String col3, String col4) {
    final int wQty = 4;
    final int wRate = columns == 32 ? 6 : 8;
    final int wAmt = columns == 32 ? 7 : 10;
    final int wItem = columns - wQty - wRate - wAmt;

    final cItem = col1.padRight(wItem).substring(0, wItem);
    final cQty = col2.padLeft(wQty).substring(0, wQty);
    final cRate = col3.padLeft(wRate).substring(0, wRate);
    final cAmt = col4.padLeft(wAmt).substring(0, wAmt);

    textLine("$cItem$cQty$cRate$cAmt");
    return this;
  }

  /// 5-Column table layout for 80mm (#, Item, Qty, Rate, Amount) with clean spacing & wrapping.
  EscPosGenerator table5Col(String col1, String col2, String col3, String col4, String col5) {
    final int wSno = columns <= 36 ? 2 : 3;
    final int wQty = columns <= 36 ? 4 : 5;
    final int wRate = columns <= 36 ? 7 : 9;
    final int wAmt = columns <= 36 ? 8 : 11;
    final int wItem = (columns - wSno - wQty - wRate - wAmt).clamp(6, 40);

    final cSno = col1.padRight(wSno).substring(0, wSno);
    final itemMax = wItem > 2 ? wItem - 1 : wItem;
    final wrappedItem = wrapText(col2, itemMax);
    final firstItem = (wrappedItem.isNotEmpty ? wrappedItem.first : "").padRight(wItem).substring(0, wItem);
    final cQty = col3.padLeft(wQty).substring(0, wQty);
    final cRate = col4.padLeft(wRate).substring(0, wRate);
    final cAmt = col5.padLeft(wAmt).substring(0, wAmt);

    textLine("$cSno$firstItem$cQty$cRate$cAmt");

    for (int i = 1; i < wrappedItem.length; i++) {
      textLine("${' ' * wSno}${wrappedItem[i]}");
    }
    return this;
  }

  /// ESC/POS Standard 1D Barcode (Code 128 Subset B).
  /// Auto-clamps module width on 58mm printers (384 dots max) so barcodes stay centered & scannable.
  EscPosGenerator barcode(String data, {int height = 46, int width = 2, bool showHumanText = true}) {
    if (data.isEmpty) return this;
    final isNarrowPaper = paperSize == PrinterPaperSize.mm58 || columns <= 36;
    final effectiveWidth = isNarrowPaper ? 1 : (data.length > 16 ? 1 : width.clamp(1, 6));
    final effectiveHeight = isNarrowPaper ? height.clamp(32, 48) : height.clamp(36, 80);

    center();
    // GS h <height>: Set barcode height (1-255)
    _builder.add(Uint8List.fromList([gs, 0x68, effectiveHeight]));
    // GS w <width>: Set module width (1-6)
    _builder.add(Uint8List.fromList([gs, 0x77, effectiveWidth]));
    // GS H 2: Print HRI characters below barcode; GS H 0: Hide HRI text
    _builder.add(Uint8List.fromList([gs, 0x48, showHumanText ? 0x02 : 0x00]));
    // GS k 73: Format B Code 128 ({B + text)
    final code128Text = "{B$data";
    final dataBytes = latin1.encode(code128Text);
    _builder.add(Uint8List.fromList([gs, 0x6B, 73, dataBytes.length]));
    _builder.add(dataBytes);
    feed(1);
    left();
    return this;
  }

  /// Generates a standard Model 2 ESC/POS QR Code byte command sequence.
  EscPosGenerator qrCode(String data, {int size = 5}) {
    final dataBytes = utf8.encode(data);
    final dataLength = dataBytes.length;

    // 1. QR Code Model 2: 1D 28 6B 04 00 31 41 32 00
    _builder.add(Uint8List.fromList([gs, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]));

    // 2. QR Code Module Size (1-8, default 5): 1D 28 6B 03 00 31 43 <size>
    final safeSize = size.clamp(1, 8);
    _builder.add(Uint8List.fromList([gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, safeSize]));

    // 3. Error Correction Level M: 1D 28 6B 03 00 31 45 31
    _builder.add(Uint8List.fromList([gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]));

    // 4. Store Data: 1D 28 6B pL pH 31 50 30 <data>
    final pL = (dataLength + 3) % 256;
    final pH = (dataLength + 3) ~/ 256;
    _builder.add(Uint8List.fromList([gs, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]));
    _builder.add(dataBytes);

    // 5. Print QR Code: 1D 28 6B 03 00 31 51 30
    _builder.add(Uint8List.fromList([gs, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]));
    feed(1);
    return this;
  }

  /// Appends dynamic NPCI UPI Payment QR Code.
  EscPosGenerator upiPaymentQr({
    required String upiId,
    required double amount,
    String merchantName = "Merchant",
  }) {
    final upiUrl = "upi://pay?pa=$upiId&pn=$merchantName&am=${amount.toStringAsFixed(2)}&cu=INR";
    center();
    textLine("Scan To Pay (UPI):", bold: true);
    qrCode(upiUrl, size: 5);
    textLine("Amount: Rs. ${amount.toStringAsFixed(2)}", bold: true);
    left();
    return this;
  }

  EscPosGenerator kickCashDrawer() {
    _builder.add(openCashDrawer);
    return this;
  }

  EscPosGenerator cut({bool full = false}) {
    feed(2);
    _builder.add(full ? paperCutFull : paperCutPartial);
    return this;
  }

  Uint8List toBytes() {
    return _builder.toBytes();
  }

  String toBase64() {
    return base64Encode(toBytes());
  }

  /// Applies requested ReceiptAlignment command.
  void setAlignment(ReceiptAlignment alignment) {
    switch (alignment) {
      case ReceiptAlignment.left:
        left();
        break;
      case ReceiptAlignment.right:
        right();
        break;
      case ReceiptAlignment.center:
        center();
        break;
    }
  }

  /// Builds a standard test print ESC/POS receipt
  static Uint8List buildTestReceipt(PrinterConfigurationModel config) {
    final gen = EscPosGenerator.fromModel(config);
    gen.center();
    gen.textLine("LISTPOS", bold: true, doubleSize: true);
    gen.textLine("TEST PRINT", bold: true);
    gen.textLine("Date: ${DateTime.now().toLocal().toString().split('.')[0]}");
    gen.left();
    gen.divider();
    gen.row("Printer Name:", config.printerName);
    gen.row("Connection:", config.connectionType.name.toUpperCase());
    if (config.ipAddress != null && config.ipAddress!.isNotEmpty) {
      gen.row("IP Address:", "${config.ipAddress}:${config.port}");
    }
    if (config.usbDeviceName != null && config.usbDeviceName!.isNotEmpty) {
      gen.row("USB Device:", config.usbDeviceName!);
    }
    if (config.bluetoothMacAddress != null && config.bluetoothMacAddress!.isNotEmpty) {
      gen.row("Bluetooth MAC:", config.bluetoothMacAddress!);
    }
    gen.row("Paper Width:", config.is58mm ? "58mm (${config.effectiveColumns} Col)" : "80mm (${config.effectiveColumns} Col)");
    gen.row("Auto-Cut:", config.autoCutReceipt ? "Enabled" : "Disabled");
    gen.row("Cash Drawer:", config.openCashDrawer ? "Enabled" : "Disabled");
    gen.divider();
    gen.center();
    gen.textLine("Thermal Printer Working Properly!");
    gen.textLine("Thank You!");
    gen.feed(2);

    if (config.openCashDrawer) {
      gen.kickCashDrawer();
    }
    if (config.autoCutReceipt) {
      gen.cut();
    }
    return gen.toBytes();
  }

  /// Builds a Kitchen Order Token (KOT) / Order Token matching the sample printer specification.
  static Uint8List buildTokenReceipt({
    required List<TokenItemModel> items,
    required String orderId,
    required String tokenNumber,
    String? title,
    bool isEstimate = false,
    PrinterConfigurationModel? config,
    PrinterPaperSize paperSize = PrinterPaperSize.mm80,
  }) {
    final effectivePaperSize = config?.paperSize ?? paperSize;
    final gen = EscPosGenerator(
      columns: effectivePaperSize == PrinterPaperSize.mm58 ? 32 : 48,
      paperSize: effectivePaperSize,
    );

    final now = DateTime.now();
    final dateStr = "${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}-${now.year}";
    final timeStr = "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}";

    gen.center();
    final heading = isEstimate ? "TOKEN (Estimate)" : (title ?? "KITCHEN ORDER TOKEN");
    gen.textLine(heading, bold: true, doubleSize: true);
    gen.feed(1);
    gen.left();

    gen.row("Bill No: $orderId", "$dateStr $timeStr");
    gen.divider("-");

    if (effectivePaperSize == PrinterPaperSize.mm58) {
      gen.table3Col("Item", "Qty", "Price");
      gen.divider("-");
      for (final item in items) {
        final name = item.itemName.length > 14 ? item.itemName.substring(0, 14) : item.itemName;
        gen.table3Col(name, item.quantity.toStringAsFixed(0), item.amount.toStringAsFixed(0));
      }
    } else {
      gen.table4Col("S.No Item", "Qty", "Rate", "Price");
      gen.divider("-");
      for (final item in items) {
        final label = "${item.slNo}. ${item.itemName}";
        gen.table4Col(
          label,
          item.quantity.toStringAsFixed(0),
          item.rate.toStringAsFixed(0),
          item.amount.toStringAsFixed(0),
        );
      }
    }

    gen.divider("=");
    gen.center();
    gen.textLine("YOUR ORDER NO: $tokenNumber", bold: true, doubleSize: true);
    gen.feed(2);

    if (config?.autoCutReceipt ?? true) {
      gen.cut(full: false);
    }
    return gen.toBytes();
  }

  /// Builds a customer retail invoice thermal receipt dynamically adapting to 58mm or 80mm.
  static Uint8List buildInvoiceReceipt({
    required PrinterConfigurationModel config,
    ReceiptDesignModel? design,
    required String shopName,
    required String invoiceNumber,
    required String cashierName,
    required String customerName,
    required String customerMobile,
    required List<Map<String, dynamic>> items,
    required double subTotal,
    required double discountAmount,
    double? taxableAmount,
    required double taxAmount,
    required double grandTotal,
    required String paymentMode,
    List<Map<String, dynamic>>? splitPayments,
    String? upiId,
    String? footerNote,
    DateTime? invoiceDateUtc,
    double? paidAmount,
    double? balanceAmount,
    String? shopAddress,
    String? shopContact,
    String? gstin,
    bool isIgst = false,
    String brandName = "ListPos",
  }) {
    final gen = EscPosGenerator.fromModel(config);
    final effectiveDesign = design ?? config.receiptDesign;
    final is58 = config.is58mm;
    final cols = gen.columns;
    final isHighDensity = config.printDensity >= 3;

    // 1. Header: ListPos Branding & Shop Details
    gen.setAlignment(effectiveDesign.headerAlignment);
    if (effectiveDesign.showListPosLogo) {
      gen.textLine(brandName.toUpperCase(), bold: true);
    }
    if (effectiveDesign.showShopName) {
      final shopFitsDoubleWidth = shopName.length <= (cols ~/ 2);
      if (shopFitsDoubleWidth && !is58) {
        gen.textLine(shopName, bold: true, doubleSize: true);
      } else {
        gen.wrappedTextLines(shopName, bold: true, doubleHeight: true);
      }
    }
    if (effectiveDesign.showShopAddress && shopAddress != null && shopAddress.isNotEmpty) {
      gen.wrappedTextLines(shopAddress, bold: isHighDensity);
    }
    if (effectiveDesign.showPhoneNumber && shopContact != null && shopContact.isNotEmpty) {
      gen.textLine("Phone: $shopContact", bold: isHighDensity);
    }
    if (effectiveDesign.showGstin && gstin != null && gstin.isNotEmpty) {
      gen.textLine("GSTIN: $gstin", bold: true);
    }
    if (config.headerCustomText != null && config.headerCustomText!.isNotEmpty) {
      gen.wrappedTextLines(config.headerCustomText!);
    }
    gen.center();
    gen.divider("-");
    gen.textLine("TAX INVOICE", bold: true);
    gen.divider("-");

    // 2. Invoice Metadata (Combined Date & Time into ONE field)
    gen.left();
    final dt = (invoiceDateUtc ?? DateTime.now()).toLocal();
    final day = dt.day.toString().padLeft(2, "0");
    final month = dt.month.toString().padLeft(2, "0");
    final year = dt.year.toString();
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, "0");
    final ampm = dt.hour >= 12 ? "PM" : "AM";
    final formattedDateTime = "$day-$month-$year ${hour.toString().padLeft(2, '0')}:$minute $ampm";
    final cashierLabel = cashierName.isNotEmpty ? cashierName : "Counter";

    if (is58) {
      if (effectiveDesign.showBillNumber) {
        gen.wrappedTextLines("Bill No: $invoiceNumber", bold: true);
      }
      if (effectiveDesign.showDateTime) {
        gen.textLine("Date: $formattedDateTime");
      }
      if (effectiveDesign.showCashierName) {
        gen.wrappedTextLines("Cashier: $cashierLabel");
      }
    } else {
      if (effectiveDesign.showBillNumber && effectiveDesign.showDateTime) {
        gen.row("Bill No: $invoiceNumber", "Date: $formattedDateTime", bold: isHighDensity);
      } else {
        if (effectiveDesign.showBillNumber) {
          gen.wrappedTextLines("Bill No: $invoiceNumber", bold: true);
        }
        if (effectiveDesign.showDateTime) {
          gen.textLine("Date: $formattedDateTime");
        }
      }
      if (effectiveDesign.showCashierName) {
        gen.wrappedTextLines("Cashier: $cashierLabel");
      }
    }

    // 3. Customer Information (Conditional: hidden if empty / Walk-in placeholder)
    final cleanCustomer = customerName.trim();
    final cleanMobile = customerMobile.trim();
    final isCustomerAvailable = cleanCustomer.isNotEmpty &&
        cleanCustomer.toLowerCase() != "walk-in" &&
        cleanCustomer.toLowerCase() != "walk-in customer" &&
        cleanCustomer.toLowerCase() != "walk-in guest";

    final showCustNameLine = effectiveDesign.showCustomerName && isCustomerAvailable;
    final showCustMobileLine = effectiveDesign.showCustomerMobile && cleanMobile.isNotEmpty && isCustomerAvailable;

    if (showCustNameLine || showCustMobileLine) {
      gen.divider("-");
      if (is58) {
        if (showCustNameLine) {
          gen.wrappedTextLines("Customer: $cleanCustomer", bold: true);
        }
        if (showCustMobileLine) {
          gen.textLine("Mobile: $cleanMobile");
        }
      } else {
        gen.row(
          showCustNameLine ? "Customer: $cleanCustomer" : "",
          showCustMobileLine ? "Mobile: $cleanMobile" : "",
        );
      }
    }
    gen.divider("-");

    // 4. Product Items Table (Adapts dynamically to 58mm vs 80mm)
    if (is58) {
      gen.row(
        effectiveDesign.showItemName ? "Item" : "",
        effectiveDesign.showQuantity ? "Qty" : "",
        bold: true,
      );
      gen.divider("-");

      int itemIdx = 1;
      for (final it in items) {
        final rawName = (it["productName"] as String? ?? it["productNameSnapshot"] as String? ?? "Item").trim();
        final qty = (it["quantity"] as num?)?.toInt() ?? 1;
        final rate = (it["unitPrice"] as num?)?.toDouble() ?? 0.0;
        final total = (it["lineTotal"] as num?)?.toDouble() ?? 0.0;
        final labelName = effectiveDesign.showSerialNumber
            ? "$itemIdx. ${rawName.isEmpty ? 'Item' : rawName}"
            : (rawName.isEmpty ? "Item" : rawName);

        if (effectiveDesign.showItemName || effectiveDesign.showQuantity) {
          final nameWidth = (cols - 6).clamp(12, 32);
          final nameLines = effectiveDesign.showItemName ? wrapText(labelName, nameWidth) : ["#$itemIdx"];
          final firstLine = nameLines.isNotEmpty ? nameLines.first : "Item";
          gen.row(
            firstLine,
            effectiveDesign.showQuantity ? qty.toString() : "",
            bold: isHighDensity,
          );
          for (int i = 1; i < nameLines.length; i++) {
            gen.textLine(nameLines[i], bold: isHighDensity);
          }
        }
        if (effectiveDesign.showRate) {
          gen.row("Rate:", "Rs.${rate.toStringAsFixed(2)}");
        }
        if (effectiveDesign.showAmount) {
          gen.row("Amount:", "Rs.${total.toStringAsFixed(2)}", bold: true);
        }
        if (itemIdx < items.length) {
          gen.textLine("-" * cols);
        }
        itemIdx++;
      }
    } else {
      gen.table5Col(
        effectiveDesign.showSerialNumber ? "#" : "",
        effectiveDesign.showItemName ? "Item" : "",
        effectiveDesign.showQuantity ? "Qty" : "",
        effectiveDesign.showRate ? "Rate" : "",
        effectiveDesign.showAmount ? "Amount" : "",
      );
      gen.divider("-");

      int itemIdx = 1;
      for (final it in items) {
        final name = (it["productName"] as String? ?? it["productNameSnapshot"] as String? ?? "Item").trim();
        final qty = (it["quantity"] as num?)?.toInt() ?? 1;
        final rate = (it["unitPrice"] as num?)?.toDouble() ?? 0.0;
        final total = (it["lineTotal"] as num?)?.toDouble() ?? 0.0;

        gen.table5Col(
          effectiveDesign.showSerialNumber ? "$itemIdx" : "",
          effectiveDesign.showItemName ? name : "",
          effectiveDesign.showQuantity ? qty.toString() : "",
          effectiveDesign.showRate ? rate.toStringAsFixed(2) : "",
          effectiveDesign.showAmount ? total.toStringAsFixed(2) : "",
        );
        itemIdx++;
      }
    }

    // 5. Billing Summary (Uses exact billing values, no recalculation)
    gen.divider("-");
    if (effectiveDesign.showSubtotal) {
      gen.row("Subtotal:", "Rs.${subTotal.toStringAsFixed(2)}");
    }
    if (effectiveDesign.showDiscount && discountAmount > 0) {
      gen.row("Discount:", "-Rs.${discountAmount.toStringAsFixed(2)}");
    }
    final effectiveTaxable = taxableAmount ?? (subTotal - discountAmount).clamp(0.0, double.infinity);
    if (effectiveDesign.showTaxableAmount) {
      gen.row("Taxable Amount:", "Rs.${effectiveTaxable.toStringAsFixed(2)}");
    }

    if (taxAmount > 0) {
      if (isIgst) {
        if (effectiveDesign.showIgst) {
          gen.row("IGST:", "Rs.${taxAmount.toStringAsFixed(2)}");
        }
      } else {
        final halfTax = taxAmount / 2;
        if (effectiveDesign.showCgst) {
          gen.row("CGST:", "Rs.${halfTax.toStringAsFixed(2)}");
        }
        if (effectiveDesign.showSgst) {
          gen.row("SGST:", "Rs.${halfTax.toStringAsFixed(2)}");
        }
      }
    }

    if (effectiveDesign.showGrandTotal) {
      gen.divider("-");
      final grandLabel = "GRAND TOTAL:";
      final grandValue = "Rs.${grandTotal.toStringAsFixed(2)}";
      gen.row(
        grandLabel,
        grandValue,
        bold: true,
        doubleHeight: is58 || config.fontSize == PrinterFontSize.large || (grandLabel.length + grandValue.length + 1) > (cols ~/ 2),
      );
      gen.divider("-");
    }

    // 6. Payment Information
    final effectivePaid = paidAmount ?? grandTotal;
    if (effectiveDesign.showPaymentMode) {
      if (splitPayments != null && splitPayments.length > 1) {
        gen.textLine("Split Payments:", bold: true);
        for (final leg in splitPayments) {
          final mode = leg["mode"]?.toString() ?? "Cash";
          final amt = (leg["amount"] as num?)?.toDouble() ?? 0.0;
          gen.row("  $mode:", "Rs.${amt.toStringAsFixed(2)}");
        }
      } else {
        gen.row("Payment Mode:", paymentMode, bold: true);
      }
    }
    if (effectiveDesign.showPaidAmount) {
      gen.row("Paid:", "Rs.${effectivePaid.toStringAsFixed(2)}");
    }
    if (effectiveDesign.showBalanceOrChange) {
      if (effectivePaid > grandTotal + 0.009) {
        gen.row("Change:", "Rs.${(effectivePaid - grandTotal).toStringAsFixed(2)}");
      }
      if (balanceAmount != null && balanceAmount > 0) {
        gen.row("Balance Due:", "Rs.${balanceAmount.toStringAsFixed(2)}", bold: true);
      }
    }

    // 7. Dynamic Barcode
    if (effectiveDesign.showBarcode) {
      gen.feed(1);
      gen.barcode(
        invoiceNumber,
        height: is58 ? 42 : 50,
        showHumanText: effectiveDesign.showInvoiceNumberBelowBarcode,
      );
    }

    // Dynamic UPI QR Code (Only if configured and available)
    if (effectiveDesign.showUpiQr && config.printQrCode && upiId != null && upiId.isNotEmpty && grandTotal > 0) {
      gen.upiPaymentQr(upiId: upiId, amount: grandTotal, merchantName: shopName);
    }

    // 8. Receipt Footer
    if (effectiveDesign.showThankYouMessage) {
      gen.setAlignment(effectiveDesign.footerAlignment);
      final msg = (footerNote != null && footerNote.isNotEmpty)
          ? footerNote
          : (effectiveDesign.thankYouMessage.isNotEmpty
              ? effectiveDesign.thankYouMessage
              : (config.footerCustomText ?? "Thank You!\nVisit Again!"));
      for (final line in msg.split("\n")) {
        if (line.trim().isNotEmpty) {
          gen.wrappedTextLines(line.trim(), bold: true);
        }
      }
    }

    if (config.openCashDrawer) {
      gen.kickCashDrawer();
    }
    if (config.autoCutReceipt) {
      gen.cut();
    } else {
      gen.feed(1);
    }

    return gen.toBytes();
  }
}
