class SubscriptionPlanModel {
  final int id;
  final String planCode;
  final String planName;
  final String? description;
  final int planType;
  final double monthlyPrice;
  final double yearlyPrice;
  final int trialDurationDays;
  final int maxCashierUsers;
  final int maxProducts;
  final bool enableBilling;
  final bool enableReports;
  final bool enableGst;
  final bool enablePrinterCustomization;
  final bool enableOfflinePos;
  final int displayOrder;
  final bool isActive;

  const SubscriptionPlanModel({
    required this.id,
    required this.planCode,
    required this.planName,
    this.description,
    required this.planType,
    required this.monthlyPrice,
    required this.yearlyPrice,
    required this.trialDurationDays,
    required this.maxCashierUsers,
    required this.maxProducts,
    required this.enableBilling,
    required this.enableReports,
    required this.enableGst,
    required this.enablePrinterCustomization,
    required this.enableOfflinePos,
    required this.displayOrder,
    required this.isActive,
  });

  factory SubscriptionPlanModel.fromJson(Map<String, dynamic> json) {
    return SubscriptionPlanModel(
      id: (json["id"] as num?)?.toInt() ?? 0,
      planCode: json["planCode"]?.toString() ?? "",
      planName: json["planName"]?.toString() ?? "",
      description: json["description"]?.toString(),
      planType: _parseEnumInt(json["planType"], 2),
      monthlyPrice: (json["monthlyPrice"] as num?)?.toDouble() ?? 0,
      yearlyPrice: (json["yearlyPrice"] as num?)?.toDouble() ?? 0,
      trialDurationDays: (json["trialDurationDays"] as num?)?.toInt() ?? 14,
      maxCashierUsers: (json["maxCashierUsers"] as num?)?.toInt() ?? 2,
      maxProducts: (json["maxProducts"] as num?)?.toInt() ?? 100,
      enableBilling: json["enableBilling"] as bool? ?? true,
      enableReports: json["enableReports"] as bool? ?? true,
      enableGst: json["enableGst"] as bool? ?? true,
      enablePrinterCustomization: json["enablePrinterCustomization"] as bool? ?? true,
      enableOfflinePos: json["enableOfflinePos"] as bool? ?? true,
      displayOrder: (json["displayOrder"] as num?)?.toInt() ?? 1,
      isActive: json["isActive"] as bool? ?? true,
    );
  }
}

class TenantSubscriptionModel {
  final int id;
  final int companyId;
  final String companyName;
  final String? tenantCode;
  final int planId;
  final String planCode;
  final String planName;
  final int status;
  final int billingCycle;
  final DateTime startsAtUtc;
  final DateTime? trialEndsAtUtc;
  final DateTime currentPeriodEndUtc;
  final DateTime? nextRenewalAtUtc;
  final DateTime? graceEndsAtUtc;
  final bool autoRenew;
  final int remainingTrialDays;
  final int remainingPeriodDays;
  final int maxCashierUsers;
  final int currentCashierUsers;
  final int maxProducts;
  final int currentProducts;
  final bool enableBilling;
  final bool enableReports;
  final bool enableGst;
  final bool enablePrinterCustomization;
  final bool enableOfflinePos;
  final String? notes;

  const TenantSubscriptionModel({
    required this.id,
    required this.companyId,
    required this.companyName,
    this.tenantCode,
    required this.planId,
    required this.planCode,
    required this.planName,
    required this.status,
    required this.billingCycle,
    required this.startsAtUtc,
    this.trialEndsAtUtc,
    required this.currentPeriodEndUtc,
    this.nextRenewalAtUtc,
    this.graceEndsAtUtc,
    required this.autoRenew,
    required this.remainingTrialDays,
    required this.remainingPeriodDays,
    required this.maxCashierUsers,
    required this.currentCashierUsers,
    required this.maxProducts,
    required this.currentProducts,
    required this.enableBilling,
    required this.enableReports,
    required this.enableGst,
    required this.enablePrinterCustomization,
    required this.enableOfflinePos,
    this.notes,
  });

  String get statusLabel {
    switch (status) {
      case 1:
        return "Active";
      case 2:
        return "Trial Active";
      case 3:
        return "Payment Pending";
      case 4:
        return "Renewal Due";
      case 5:
        return "Expired";
      case 6:
        return "Suspended";
      case 7:
        return "Cancelled";
      default:
        return "Unknown";
    }
  }

  bool get isTrial => status == 2;
  bool get isExpiredOrSuspended => status == 5 || status == 6 || status == 7;

  bool isWithinGraceAt(DateTime nowUtc) {
    if (status == 6 || status == 7) return false;
    if (status == 1 || status == 2 || status == 3 || status == 4) return true;
    return graceEndsAtUtc != null && graceEndsAtUtc!.isAfter(nowUtc);
  }

  factory TenantSubscriptionModel.fromJson(Map<String, dynamic> json) {
    return TenantSubscriptionModel(
      id: (json["id"] as num?)?.toInt() ?? 0,
      companyId: (json["companyId"] as num?)?.toInt() ?? 0,
      companyName: json["companyName"]?.toString() ?? "",
      tenantCode: json["tenantCode"]?.toString(),
      planId: (json["planId"] as num?)?.toInt() ?? 0,
      planCode: json["planCode"]?.toString() ?? "",
      planName: json["planName"]?.toString() ?? "",
      status: _parseEnumInt(json["status"], 1),
      billingCycle: _parseEnumInt(json["billingCycle"], 2),
      startsAtUtc: DateTime.tryParse(json["startsAtUtc"]?.toString() ?? "") ?? DateTime.now().toUtc(),
      trialEndsAtUtc: DateTime.tryParse(json["trialEndsAtUtc"]?.toString() ?? ""),
      currentPeriodEndUtc: DateTime.tryParse(json["currentPeriodEndUtc"]?.toString() ?? "") ?? DateTime.now().toUtc(),
      nextRenewalAtUtc: DateTime.tryParse(json["nextRenewalAtUtc"]?.toString() ?? ""),
      graceEndsAtUtc: DateTime.tryParse(json["graceEndsAtUtc"]?.toString() ?? ""),
      autoRenew: json["autoRenew"] as bool? ?? true,
      remainingTrialDays: (json["remainingTrialDays"] as num?)?.toInt() ?? 0,
      remainingPeriodDays: (json["remainingPeriodDays"] as num?)?.toInt() ?? 0,
      maxCashierUsers: (json["maxCashierUsers"] as num?)?.toInt() ?? 5,
      currentCashierUsers: (json["currentCashierUsers"] as num?)?.toInt() ?? 0,
      maxProducts: (json["maxProducts"] as num?)?.toInt() ?? 500,
      currentProducts: (json["currentProducts"] as num?)?.toInt() ?? 0,
      enableBilling: json["enableBilling"] as bool? ?? true,
      enableReports: json["enableReports"] as bool? ?? true,
      enableGst: json["enableGst"] as bool? ?? true,
      enablePrinterCustomization: json["enablePrinterCustomization"] as bool? ?? true,
      enableOfflinePos: json["enableOfflinePos"] as bool? ?? true,
      notes: json["notes"]?.toString(),
    );
  }
}

class SubscriptionInvoiceModel {
  final int id;
  final String invoiceNumber;
  final String planName;
  final double totalAmount;
  final String currencyCode;
  final int status;
  final DateTime issuedAtUtc;
  final DateTime billingPeriodEndUtc;

  const SubscriptionInvoiceModel({
    required this.id,
    required this.invoiceNumber,
    required this.planName,
    required this.totalAmount,
    required this.currencyCode,
    required this.status,
    required this.issuedAtUtc,
    required this.billingPeriodEndUtc,
  });

  factory SubscriptionInvoiceModel.fromJson(Map<String, dynamic> json) {
    return SubscriptionInvoiceModel(
      id: (json["id"] as num?)?.toInt() ?? 0,
      invoiceNumber: json["invoiceNumber"]?.toString() ?? "",
      planName: json["planName"]?.toString() ?? "",
      totalAmount: (json["totalAmount"] as num?)?.toDouble() ?? 0,
      currencyCode: json["currencyCode"]?.toString() ?? "INR",
      status: _parseEnumInt(json["status"], 2),
      issuedAtUtc: DateTime.tryParse(json["issuedAtUtc"]?.toString() ?? "") ?? DateTime.now().toUtc(),
      billingPeriodEndUtc: DateTime.tryParse(json["billingPeriodEndUtc"]?.toString() ?? "") ?? DateTime.now().toUtc(),
    );
  }
}

class SaasPaymentTransactionModel {
  final int id;
  final int companyId;
  final String companyName;
  final String planName;
  final int billingCycle;
  final int gatewayProvider;
  final String gatewayOrderId;
  final String? gatewayPaymentId;
  final double amount;
  final String currencyCode;
  final int status;
  final String? failureReason;
  final String? refundReference;
  final double? refundedAmount;
  final DateTime createdAtUtc;

  const SaasPaymentTransactionModel({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.planName,
    required this.billingCycle,
    required this.gatewayProvider,
    required this.gatewayOrderId,
    this.gatewayPaymentId,
    required this.amount,
    required this.currencyCode,
    required this.status,
    this.failureReason,
    this.refundReference,
    this.refundedAmount,
    required this.createdAtUtc,
  });

  String get statusLabel {
    switch (status) {
      case 1:
        return "Initiated";
      case 2:
        return "Succeeded";
      case 3:
        return "Failed";
      case 4:
        return "Refunded";
      default:
        return "Unknown";
    }
  }

  factory SaasPaymentTransactionModel.fromJson(Map<String, dynamic> json) {
    return SaasPaymentTransactionModel(
      id: (json["id"] as num?)?.toInt() ?? 0,
      companyId: (json["companyId"] as num?)?.toInt() ?? 0,
      companyName: json["companyName"]?.toString() ?? "",
      planName: json["planName"]?.toString() ?? "",
      billingCycle: _parseEnumInt(json["billingCycle"], 2),
      gatewayProvider: _parseEnumInt(json["gatewayProvider"], 1),
      gatewayOrderId: json["gatewayOrderId"]?.toString() ?? "",
      gatewayPaymentId: json["gatewayPaymentId"]?.toString(),
      amount: (json["amount"] as num?)?.toDouble() ?? 0,
      currencyCode: json["currencyCode"]?.toString() ?? "INR",
      status: _parseEnumInt(json["status"], 1),
      failureReason: json["failureReason"]?.toString(),
      refundReference: json["refundReference"]?.toString(),
      refundedAmount: (json["refundedAmount"] as num?)?.toDouble(),
      createdAtUtc: DateTime.tryParse(json["createdAtUtc"]?.toString() ?? "") ?? DateTime.now().toUtc(),
    );
  }
}

class OnboardingStepModel {
  final String stepKey;
  final String title;
  final String description;
  final bool completed;
  final String actionRoute;

  const OnboardingStepModel({
    required this.stepKey,
    required this.title,
    required this.description,
    required this.completed,
    required this.actionRoute,
  });

  factory OnboardingStepModel.fromJson(Map<String, dynamic> json) {
    return OnboardingStepModel(
      stepKey: json["stepKey"]?.toString() ?? "",
      title: json["title"]?.toString() ?? "",
      description: json["description"]?.toString() ?? "",
      completed: json["completed"] as bool? ?? false,
      actionRoute: json["actionRoute"]?.toString() ?? "/admin/dashboard",
    );
  }
}

class OnboardingChecklistModel {
  final int companyId;
  final String companyName;
  final String? tenantCode;
  final int completedSteps;
  final int totalSteps;
  final int completionPercentage;
  final List<OnboardingStepModel> steps;

  const OnboardingChecklistModel({
    required this.companyId,
    required this.companyName,
    this.tenantCode,
    required this.completedSteps,
    required this.totalSteps,
    required this.completionPercentage,
    required this.steps,
  });

  factory OnboardingChecklistModel.fromJson(Map<String, dynamic> json) {
    return OnboardingChecklistModel(
      companyId: (json["companyId"] as num?)?.toInt() ?? 0,
      companyName: json["companyName"]?.toString() ?? "",
      tenantCode: json["tenantCode"]?.toString(),
      completedSteps: (json["completedSteps"] as num?)?.toInt() ?? 0,
      totalSteps: (json["totalSteps"] as num?)?.toInt() ?? 7,
      completionPercentage: (json["completionPercentage"] as num?)?.toInt() ?? 0,
      steps: (json["steps"] as List<dynamic>? ?? [])
          .map((e) => OnboardingStepModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SAdminSaasOverviewModel {
  final int totalTenants;
  final int activeTenants;
  final int trialTenants;
  final int expiredSubscriptions;
  final int suspendedTenants;
  final double totalSubscriptionRevenue;
  final double monthlyRecurringRevenue;
  final double annualRecurringRevenue;
  final int upcomingRenewalsCount;

  const SAdminSaasOverviewModel({
    required this.totalTenants,
    required this.activeTenants,
    required this.trialTenants,
    required this.expiredSubscriptions,
    required this.suspendedTenants,
    required this.totalSubscriptionRevenue,
    required this.monthlyRecurringRevenue,
    required this.annualRecurringRevenue,
    required this.upcomingRenewalsCount,
  });

  factory SAdminSaasOverviewModel.fromJson(Map<String, dynamic> json) {
    return SAdminSaasOverviewModel(
      totalTenants: (json["totalTenants"] as num?)?.toInt() ?? 0,
      activeTenants: (json["activeTenants"] as num?)?.toInt() ?? 0,
      trialTenants: (json["trialTenants"] as num?)?.toInt() ?? 0,
      expiredSubscriptions: (json["expiredSubscriptions"] as num?)?.toInt() ?? 0,
      suspendedTenants: (json["suspendedTenants"] as num?)?.toInt() ?? 0,
      totalSubscriptionRevenue: (json["totalSubscriptionRevenue"] as num?)?.toDouble() ?? 0,
      monthlyRecurringRevenue: (json["monthlyRecurringRevenue"] as num?)?.toDouble() ?? 0,
      annualRecurringRevenue: (json["annualRecurringRevenue"] as num?)?.toDouble() ?? 0,
      upcomingRenewalsCount: (json["upcomingRenewalsCount"] as num?)?.toInt() ?? 0,
    );
  }
}

class SupportAccessGrantModel {
  final int id;
  final int companyId;
  final String companyName;
  final int grantedByUserId;
  final String reason;
  final DateTime expiresAtUtc;
  final DateTime? revokedAtUtc;
  final bool isActive;

  const SupportAccessGrantModel({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.grantedByUserId,
    required this.reason,
    required this.expiresAtUtc,
    this.revokedAtUtc,
    required this.isActive,
  });

  factory SupportAccessGrantModel.fromJson(Map<String, dynamic> json) {
    return SupportAccessGrantModel(
      id: (json["id"] as num?)?.toInt() ?? 0,
      companyId: (json["companyId"] as num?)?.toInt() ?? 0,
      companyName: json["companyName"]?.toString() ?? "",
      grantedByUserId: (json["grantedByUserId"] as num?)?.toInt() ?? 0,
      reason: json["reason"]?.toString() ?? "",
      expiresAtUtc: DateTime.tryParse(json["expiresAtUtc"]?.toString() ?? "") ?? DateTime.now().toUtc(),
      revokedAtUtc: DateTime.tryParse(json["revokedAtUtc"]?.toString() ?? ""),
      isActive: json["isActive"] as bool? ?? false,
    );
  }
}

class PlatformCommunicationConfigModel {
  final bool emailEnabled;
  final String? smtpHost;
  final int smtpPort;
  final bool smtpUseSsl;
  final String? smtpUsername;
  final bool hasSmtpPassword;
  final String? smtpPasswordMasked;
  final String? smtpFromEmail;
  final String? smtpFromName;

  final bool smsEnabled;
  final String smsProvider;
  final String? smsApiUrl;
  final bool hasSmsApiKey;
  final String? smsApiKeyMasked;
  final bool hasSmsAuthToken;
  final String? smsAuthTokenMasked;
  final String? smsSenderId;
  final String? smsTemplateId;

  final bool whatsAppEnabled;
  final String whatsAppProvider;
  final String? whatsAppApiUrl;
  final bool hasWhatsAppAccessToken;
  final String? whatsAppAccessTokenMasked;
  final String? whatsAppPhoneNumberId;
  final String? whatsAppOtpTemplateName;

  final String otpPrimaryChannel;
  final bool otpFallbackToEmail;
  final int otpLength;
  final int otpExpiryMinutes;
  final int otpMaxAttempts;
  final String otpSubjectTemplate;

  final bool razorpayEnabled;
  final String? razorpayKeyId;
  final bool hasRazorpayKeySecret;
  final String? razorpayKeySecretMasked;
  final bool hasRazorpayWebhookSecret;
  final String? razorpayWebhookSecretMasked;

  final DateTime? updatedAtUtc;
  final String? updatedBy;

  const PlatformCommunicationConfigModel({
    required this.emailEnabled,
    this.smtpHost,
    required this.smtpPort,
    required this.smtpUseSsl,
    this.smtpUsername,
    required this.hasSmtpPassword,
    this.smtpPasswordMasked,
    this.smtpFromEmail,
    this.smtpFromName,
    required this.smsEnabled,
    required this.smsProvider,
    this.smsApiUrl,
    required this.hasSmsApiKey,
    this.smsApiKeyMasked,
    required this.hasSmsAuthToken,
    this.smsAuthTokenMasked,
    this.smsSenderId,
    this.smsTemplateId,
    required this.whatsAppEnabled,
    required this.whatsAppProvider,
    this.whatsAppApiUrl,
    required this.hasWhatsAppAccessToken,
    this.whatsAppAccessTokenMasked,
    this.whatsAppPhoneNumberId,
    this.whatsAppOtpTemplateName,
    required this.otpPrimaryChannel,
    required this.otpFallbackToEmail,
    required this.otpLength,
    required this.otpExpiryMinutes,
    required this.otpMaxAttempts,
    required this.otpSubjectTemplate,
    required this.razorpayEnabled,
    this.razorpayKeyId,
    required this.hasRazorpayKeySecret,
    this.razorpayKeySecretMasked,
    required this.hasRazorpayWebhookSecret,
    this.razorpayWebhookSecretMasked,
    this.updatedAtUtc,
    this.updatedBy,
  });

  factory PlatformCommunicationConfigModel.defaults() {
    return const PlatformCommunicationConfigModel(
      emailEnabled: false,
      smtpPort: 587,
      smtpUseSsl: true,
      hasSmtpPassword: false,
      smtpFromName: "ListPos",
      smsEnabled: false,
      smsProvider: "GenericHttp",
      hasSmsApiKey: false,
      hasSmsAuthToken: false,
      whatsAppEnabled: false,
      whatsAppProvider: "MetaCloud",
      hasWhatsAppAccessToken: false,
      otpPrimaryChannel: "Email",
      otpFallbackToEmail: true,
      otpLength: 6,
      otpExpiryMinutes: 10,
      otpMaxAttempts: 5,
      otpSubjectTemplate: "Your ListPos Verification Code",
      razorpayEnabled: false,
      hasRazorpayKeySecret: false,
      hasRazorpayWebhookSecret: false,
    );
  }

  factory PlatformCommunicationConfigModel.fromJson(Map<String, dynamic> json) {
    return PlatformCommunicationConfigModel(
      emailEnabled: json["emailEnabled"] as bool? ?? false,
      smtpHost: json["smtpHost"]?.toString(),
      smtpPort: (json["smtpPort"] as num?)?.toInt() ?? 587,
      smtpUseSsl: json["smtpUseSsl"] as bool? ?? true,
      smtpUsername: json["smtpUsername"]?.toString(),
      hasSmtpPassword: json["hasSmtpPassword"] as bool? ?? false,
      smtpPasswordMasked: json["smtpPasswordMasked"]?.toString(),
      smtpFromEmail: json["smtpFromEmail"]?.toString(),
      smtpFromName: json["smtpFromName"]?.toString() ?? "ListPos",
      smsEnabled: json["smsEnabled"] as bool? ?? false,
      smsProvider: json["smsProvider"]?.toString() ?? "GenericHttp",
      smsApiUrl: json["smsApiUrl"]?.toString(),
      hasSmsApiKey: json["hasSmsApiKey"] as bool? ?? false,
      smsApiKeyMasked: json["smsApiKeyMasked"]?.toString(),
      hasSmsAuthToken: json["hasSmsAuthToken"] as bool? ?? false,
      smsAuthTokenMasked: json["smsAuthTokenMasked"]?.toString(),
      smsSenderId: json["smsSenderId"]?.toString(),
      smsTemplateId: json["smsTemplateId"]?.toString(),
      whatsAppEnabled: json["whatsAppEnabled"] as bool? ?? false,
      whatsAppProvider: json["whatsAppProvider"]?.toString() ?? "MetaCloud",
      whatsAppApiUrl: json["whatsAppApiUrl"]?.toString(),
      hasWhatsAppAccessToken: json["hasWhatsAppAccessToken"] as bool? ?? false,
      whatsAppAccessTokenMasked: json["whatsAppAccessTokenMasked"]?.toString(),
      whatsAppPhoneNumberId: json["whatsAppPhoneNumberId"]?.toString(),
      whatsAppOtpTemplateName: json["whatsAppOtpTemplateName"]?.toString(),
      otpPrimaryChannel: json["otpPrimaryChannel"]?.toString() ?? "Email",
      otpFallbackToEmail: json["otpFallbackToEmail"] as bool? ?? true,
      otpLength: (json["otpLength"] as num?)?.toInt() ?? 6,
      otpExpiryMinutes: (json["otpExpiryMinutes"] as num?)?.toInt() ?? 10,
      otpMaxAttempts: (json["otpMaxAttempts"] as num?)?.toInt() ?? 5,
      otpSubjectTemplate: json["otpSubjectTemplate"]?.toString() ?? "Your ListPos Verification Code",
      razorpayEnabled: json["razorpayEnabled"] as bool? ?? false,
      razorpayKeyId: json["razorpayKeyId"]?.toString(),
      hasRazorpayKeySecret: json["hasRazorpayKeySecret"] as bool? ?? false,
      razorpayKeySecretMasked: json["razorpayKeySecretMasked"]?.toString(),
      hasRazorpayWebhookSecret: json["hasRazorpayWebhookSecret"] as bool? ?? false,
      razorpayWebhookSecretMasked: json["razorpayWebhookSecretMasked"]?.toString(),
      updatedAtUtc: DateTime.tryParse(json["updatedAtUtc"]?.toString() ?? ""),
      updatedBy: json["updatedBy"]?.toString(),
    );
  }
}

int _parseEnumInt(dynamic raw, int fallback) {
  if (raw is num) return raw.toInt();
  if (raw is String) {
    final parsed = int.tryParse(raw);
    if (parsed != null) return parsed;
  }
  return fallback;
}
