enum ReceiptAlignment {
  left("left", "Left"),
  center("center", "Center"),
  right("right", "Right");

  final String value;
  final String label;

  const ReceiptAlignment(this.value, this.label);

  static ReceiptAlignment fromValue(dynamic raw) {
    if (raw is int) {
      return ReceiptAlignment.values.firstWhere(
        (e) => e.index == raw,
        orElse: () => ReceiptAlignment.center,
      );
    }
    final normalized = raw?.toString().trim().toLowerCase();
    return ReceiptAlignment.values.firstWhere(
      (e) => e.value == normalized,
      orElse: () => ReceiptAlignment.center,
    );
  }
}

enum PrinterSettingsSection {
  configuration,
  design,
  testPrint,
}

/// Complete receipt layout & visibility configuration controlled by Admin.
class ReceiptDesignModel {
  // Header Settings
  final bool showListPosLogo;
  final bool showShopLogo;
  final bool showShopName;
  final bool showShopAddress;
  final bool showPhoneNumber;
  final bool showGstin;
  final ReceiptAlignment headerAlignment;

  // Invoice Information
  final bool showBillNumber;
  final bool showDateTime;
  final bool showCashierName;
  final bool showCustomerName;
  final bool showCustomerMobile;

  // Product Information
  final bool showSerialNumber;
  final bool showItemName;
  final bool showQuantity;
  final bool showRate;
  final bool showAmount;

  // Billing Summary
  final bool showSubtotal;
  final bool showDiscount;
  final bool showTaxableAmount;
  final bool showCgst;
  final bool showSgst;
  final bool showIgst;
  final bool showGrandTotal;

  // Payment Information
  final bool showPaymentMode;
  final bool showPaidAmount;
  final bool showBalanceOrChange;
  final bool showUpiQr;

  // Footer Settings
  final bool showBarcode;
  final bool showInvoiceNumberBelowBarcode;
  final bool showThankYouMessage;
  final String thankYouMessage;
  final ReceiptAlignment footerAlignment;

  const ReceiptDesignModel({
    this.showListPosLogo = true,
    this.showShopLogo = true,
    this.showShopName = true,
    this.showShopAddress = true,
    this.showPhoneNumber = true,
    this.showGstin = true,
    this.headerAlignment = ReceiptAlignment.center,
    this.showBillNumber = true,
    this.showDateTime = true,
    this.showCashierName = true,
    this.showCustomerName = true,
    this.showCustomerMobile = true,
    this.showSerialNumber = true,
    this.showItemName = true,
    this.showQuantity = true,
    this.showRate = true,
    this.showAmount = true,
    this.showSubtotal = true,
    this.showDiscount = true,
    this.showTaxableAmount = true,
    this.showCgst = true,
    this.showSgst = true,
    this.showIgst = true,
    this.showGrandTotal = true,
    this.showPaymentMode = true,
    this.showPaidAmount = true,
    this.showBalanceOrChange = true,
    this.showUpiQr = true,
    this.showBarcode = true,
    this.showInvoiceNumberBelowBarcode = true,
    this.showThankYouMessage = true,
    this.thankYouMessage = "Thank You!\nVisit Again!",
    this.footerAlignment = ReceiptAlignment.center,
  });

  factory ReceiptDesignModel.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ReceiptDesignModel();
    return ReceiptDesignModel(
      showListPosLogo: json["showListPosLogo"] as bool? ?? true,
      showShopLogo: json["showShopLogo"] as bool? ?? true,
      showShopName: json["showShopName"] as bool? ?? true,
      showShopAddress: json["showShopAddress"] as bool? ?? true,
      showPhoneNumber: json["showPhoneNumber"] as bool? ?? true,
      showGstin: json["showGstin"] as bool? ?? true,
      headerAlignment: ReceiptAlignment.fromValue(json["headerAlignment"]),
      showBillNumber: json["showBillNumber"] as bool? ?? true,
      showDateTime: json["showDateTime"] as bool? ?? true,
      showCashierName: json["showCashierName"] as bool? ?? true,
      showCustomerName: json["showCustomerName"] as bool? ?? true,
      showCustomerMobile: json["showCustomerMobile"] as bool? ?? true,
      showSerialNumber: json["showSerialNumber"] as bool? ?? true,
      showItemName: json["showItemName"] as bool? ?? true,
      showQuantity: json["showQuantity"] as bool? ?? true,
      showRate: json["showRate"] as bool? ?? true,
      showAmount: json["showAmount"] as bool? ?? true,
      showSubtotal: json["showSubtotal"] as bool? ?? true,
      showDiscount: json["showDiscount"] as bool? ?? true,
      showTaxableAmount: json["showTaxableAmount"] as bool? ?? true,
      showCgst: json["showCgst"] as bool? ?? true,
      showSgst: json["showSgst"] as bool? ?? true,
      showIgst: json["showIgst"] as bool? ?? true,
      showGrandTotal: json["showGrandTotal"] as bool? ?? true,
      showPaymentMode: json["showPaymentMode"] as bool? ?? true,
      showPaidAmount: json["showPaidAmount"] as bool? ?? true,
      showBalanceOrChange: json["showBalanceOrChange"] as bool? ?? true,
      showUpiQr: json["showUpiQr"] as bool? ?? true,
      showBarcode: json["showBarcode"] as bool? ?? true,
      showInvoiceNumberBelowBarcode:
          json["showInvoiceNumberBelowBarcode"] as bool? ?? true,
      showThankYouMessage: json["showThankYouMessage"] as bool? ?? true,
      thankYouMessage: json["thankYouMessage"] as String? ?? "Thank You!\nVisit Again!",
      footerAlignment: ReceiptAlignment.fromValue(json["footerAlignment"]),
    );
  }

  Map<String, dynamic> toJson() => {
        "showListPosLogo": showListPosLogo,
        "showShopLogo": showShopLogo,
        "showShopName": showShopName,
        "showShopAddress": showShopAddress,
        "showPhoneNumber": showPhoneNumber,
        "showGstin": showGstin,
        "headerAlignment": headerAlignment.value,
        "showBillNumber": showBillNumber,
        "showDateTime": showDateTime,
        "showCashierName": showCashierName,
        "showCustomerName": showCustomerName,
        "showCustomerMobile": showCustomerMobile,
        "showSerialNumber": showSerialNumber,
        "showItemName": showItemName,
        "showQuantity": showQuantity,
        "showRate": showRate,
        "showAmount": showAmount,
        "showSubtotal": showSubtotal,
        "showDiscount": showDiscount,
        "showTaxableAmount": showTaxableAmount,
        "showCgst": showCgst,
        "showSgst": showSgst,
        "showIgst": showIgst,
        "showGrandTotal": showGrandTotal,
        "showPaymentMode": showPaymentMode,
        "showPaidAmount": showPaidAmount,
        "showBalanceOrChange": showBalanceOrChange,
        "showUpiQr": showUpiQr,
        "showBarcode": showBarcode,
        "showInvoiceNumberBelowBarcode": showInvoiceNumberBelowBarcode,
        "showThankYouMessage": showThankYouMessage,
        "thankYouMessage": thankYouMessage,
        "footerAlignment": footerAlignment.value,
      };

  ReceiptDesignModel copyWith({
    bool? showListPosLogo,
    bool? showShopLogo,
    bool? showShopName,
    bool? showShopAddress,
    bool? showPhoneNumber,
    bool? showGstin,
    ReceiptAlignment? headerAlignment,
    bool? showBillNumber,
    bool? showDateTime,
    bool? showCashierName,
    bool? showCustomerName,
    bool? showCustomerMobile,
    bool? showSerialNumber,
    bool? showItemName,
    bool? showQuantity,
    bool? showRate,
    bool? showAmount,
    bool? showSubtotal,
    bool? showDiscount,
    bool? showTaxableAmount,
    bool? showCgst,
    bool? showSgst,
    bool? showIgst,
    bool? showGrandTotal,
    bool? showPaymentMode,
    bool? showPaidAmount,
    bool? showBalanceOrChange,
    bool? showUpiQr,
    bool? showBarcode,
    bool? showInvoiceNumberBelowBarcode,
    bool? showThankYouMessage,
    String? thankYouMessage,
    ReceiptAlignment? footerAlignment,
  }) {
    return ReceiptDesignModel(
      showListPosLogo: showListPosLogo ?? this.showListPosLogo,
      showShopLogo: showShopLogo ?? this.showShopLogo,
      showShopName: showShopName ?? this.showShopName,
      showShopAddress: showShopAddress ?? this.showShopAddress,
      showPhoneNumber: showPhoneNumber ?? this.showPhoneNumber,
      showGstin: showGstin ?? this.showGstin,
      headerAlignment: headerAlignment ?? this.headerAlignment,
      showBillNumber: showBillNumber ?? this.showBillNumber,
      showDateTime: showDateTime ?? this.showDateTime,
      showCashierName: showCashierName ?? this.showCashierName,
      showCustomerName: showCustomerName ?? this.showCustomerName,
      showCustomerMobile: showCustomerMobile ?? this.showCustomerMobile,
      showSerialNumber: showSerialNumber ?? this.showSerialNumber,
      showItemName: showItemName ?? this.showItemName,
      showQuantity: showQuantity ?? this.showQuantity,
      showRate: showRate ?? this.showRate,
      showAmount: showAmount ?? this.showAmount,
      showSubtotal: showSubtotal ?? this.showSubtotal,
      showDiscount: showDiscount ?? this.showDiscount,
      showTaxableAmount: showTaxableAmount ?? this.showTaxableAmount,
      showCgst: showCgst ?? this.showCgst,
      showSgst: showSgst ?? this.showSgst,
      showIgst: showIgst ?? this.showIgst,
      showGrandTotal: showGrandTotal ?? this.showGrandTotal,
      showPaymentMode: showPaymentMode ?? this.showPaymentMode,
      showPaidAmount: showPaidAmount ?? this.showPaidAmount,
      showBalanceOrChange: showBalanceOrChange ?? this.showBalanceOrChange,
      showUpiQr: showUpiQr ?? this.showUpiQr,
      showBarcode: showBarcode ?? this.showBarcode,
      showInvoiceNumberBelowBarcode:
          showInvoiceNumberBelowBarcode ?? this.showInvoiceNumberBelowBarcode,
      showThankYouMessage: showThankYouMessage ?? this.showThankYouMessage,
      thankYouMessage: thankYouMessage ?? this.thankYouMessage,
      footerAlignment: footerAlignment ?? this.footerAlignment,
    );
  }
}
