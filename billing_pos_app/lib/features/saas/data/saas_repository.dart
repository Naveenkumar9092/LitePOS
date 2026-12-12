import "package:flutter_riverpod/flutter_riverpod.dart";
import "../../../core/constants/api_endpoints.dart";
import "../../../core/network/dio_client.dart";
import "../../authentication/models/auth_response_model.dart";
import "../../company/data/company_repository.dart";
import "../models/saas_models.dart";

final saasRepositoryProvider = Provider<SaasRepository>((ref) {
  return SaasRepository(ref.watch(dioClientProvider));
});

class SaasRepository {
  final DioClient _dio;

  SaasRepository(this._dio);

  Future<List<SubscriptionPlanModel>> getPublicPlans() async {
    final res = await _dio.get<List<SubscriptionPlanModel>>(
      ApiEndpoints.publicPlans,
      fromJson: (json) => (json as List<dynamic>)
          .map((e) => SubscriptionPlanModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    return res.data ?? [];
  }

  Future<Map<String, dynamic>> sendRegistrationOtp({
    required String email,
    required String mobileNumber,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.publicSendOtp,
      data: {"email": email, "mobileNumber": mobileNumber},
      fromJson: (json) => json as Map<String, dynamic>,
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to send OTP.");
    }
    return res.data!;
  }

  Future<({AuthResponseModel authSession, TenantSubscriptionModel subscription, OnboardingChecklistModel checklist})> registerTenant(
    Map<String, dynamic> payload,
  ) async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.publicRegister,
      data: payload,
      fromJson: (json) => json as Map<String, dynamic>,
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Registration failed.");
    }
    final data = res.data!;
    return (
      authSession: AuthResponseModel.fromJson(data["authSession"] as Map<String, dynamic>),
      subscription: TenantSubscriptionModel.fromJson(data["subscription"] as Map<String, dynamic>),
      checklist: OnboardingChecklistModel.fromJson(data["checklist"] as Map<String, dynamic>),
    );
  }

  Future<void> submitContactInquiry({
    required String name,
    required String email,
    String? phone,
    required String subject,
    required String message,
  }) async {
    final res = await _dio.post<dynamic>(
      ApiEndpoints.publicContact,
      data: {
        "name": name,
        "email": email,
        "phone": phone,
        "subject": subject,
        "message": message,
      },
    );
    if (!res.success) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to submit inquiry.");
    }
  }

  Future<OnboardingChecklistModel> getOnboardingChecklist() async {
    final res = await _dio.get<OnboardingChecklistModel>(
      ApiEndpoints.onboardingChecklist,
      fromJson: (json) => OnboardingChecklistModel.fromJson(json as Map<String, dynamic>),
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to load checklist.");
    }
    return res.data!;
  }

  Future<TenantSubscriptionModel> getMySubscription() async {
    final res = await _dio.get<TenantSubscriptionModel>(
      ApiEndpoints.subscriptionsCurrent,
      fromJson: (json) => TenantSubscriptionModel.fromJson(json as Map<String, dynamic>),
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Subscription not found.");
    }
    return res.data!;
  }

  Future<List<SubscriptionInvoiceModel>> getMySubscriptionInvoices() async {
    final res = await _dio.get<List<SubscriptionInvoiceModel>>(
      ApiEndpoints.subscriptionsInvoices,
      fromJson: (json) => (json as List<dynamic>)
          .map((e) => SubscriptionInvoiceModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    return res.data ?? [];
  }

  Future<List<SaasPaymentTransactionModel>> getMyPaymentHistory() async {
    final res = await _dio.get<List<SaasPaymentTransactionModel>>(
      ApiEndpoints.saasPaymentsHistory,
      fromJson: (json) => (json as List<dynamic>)
          .map((e) => SaasPaymentTransactionModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    return res.data ?? [];
  }

  Future<Map<String, dynamic>> initiateSaasCheckout({
    required int planId,
    required int billingCycle,
    int provider = 1,
    String? idempotencyKey,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.saasPaymentsCheckout,
      data: {
        "planId": planId,
        "billingCycle": billingCycle,
        "provider": provider,
        "idempotencyKey": idempotencyKey,
      },
      fromJson: (json) => json as Map<String, dynamic>,
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to initiate checkout.");
    }
    return res.data!;
  }

  Future<TenantSubscriptionModel> verifySaasPayment({
    required int transactionId,
    required String gatewayOrderId,
    required String gatewayPaymentId,
    required String gatewaySignature,
  }) async {
    final res = await _dio.post<TenantSubscriptionModel>(
      ApiEndpoints.saasPaymentsVerify,
      data: {
        "transactionId": transactionId,
        "gatewayOrderId": gatewayOrderId,
        "gatewayPaymentId": gatewayPaymentId,
        "gatewaySignature": gatewaySignature,
      },
      fromJson: (json) => TenantSubscriptionModel.fromJson(json as Map<String, dynamic>),
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Payment verification failed.");
    }
    return res.data!;
  }

  // SAdmin Endpoints
  Future<SAdminSaasOverviewModel> getSAdminSaasOverview() async {
    final res = await _dio.get<SAdminSaasOverviewModel>(
      ApiEndpoints.sadminSaasOverview,
      fromJson: (json) => SAdminSaasOverviewModel.fromJson(json as Map<String, dynamic>),
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to load SaaS overview.");
    }
    return res.data!;
  }

  Future<List<TenantSubscriptionModel>> getAdminTenantSubscriptions({int? status, String? search}) async {
    final qp = <String, dynamic>{};
    if (status != null) qp["status"] = status;
    if (search != null && search.isNotEmpty) qp["search"] = search;

    final res = await _dio.get<List<TenantSubscriptionModel>>(
      ApiEndpoints.subscriptionsAdminTenants,
      queryParameters: qp,
      fromJson: (json) => (json as List<dynamic>)
          .map((e) => TenantSubscriptionModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    return res.data ?? [];
  }

  Future<void> createPlan(Map<String, dynamic> payload) async {
    final res = await _dio.post<dynamic>(ApiEndpoints.subscriptionPlans, data: payload);
    if (!res.success) throw Exception(res.message);
  }

  Future<void> assignTenantPlan(int companyId, int planId, int billingCycle, {String? reason}) async {
    final res = await _dio.post<dynamic>(
      "${ApiEndpoints.subscriptionsAdminTenants}/$companyId/assign-plan",
      data: {
        "planId": planId,
        "billingCycle": billingCycle,
        "issuePaidInvoice": true,
        "reason": reason ?? "Updated by Platform SAdmin",
      },
    );
    if (!res.success) throw Exception(res.message);
  }

  Future<void> extendTenantTrial(int companyId, int extraDays, String reason) async {
    final res = await _dio.post<dynamic>(
      "${ApiEndpoints.subscriptionsAdminTenants}/$companyId/extend-trial",
      data: {"extraDays": extraDays, "reason": reason},
    );
    if (!res.success) throw Exception(res.message);
  }

  Future<void> updateTenantSubscriptionStatus(int companyId, int status, String reason) async {
    final res = await _dio.patch<dynamic>(
      "${ApiEndpoints.subscriptionsAdminTenants}/$companyId/status",
      data: {"status": status, "reason": reason},
    );
    if (!res.success) throw Exception(res.message);
  }

  Future<List<SaasPaymentTransactionModel>> getAdminTransactions({int? status}) async {
    final res = await _dio.get<List<SaasPaymentTransactionModel>>(
      ApiEndpoints.saasPaymentsAdminTransactions,
      queryParameters: status != null ? {"status": status} : null,
      fromJson: (json) => (json as List<dynamic>)
          .map((e) => SaasPaymentTransactionModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    return res.data ?? [];
  }

  Future<void> refundAdminTransaction(int txnId, {double? amount, required String reason}) async {
    final res = await _dio.post<dynamic>(
      "${ApiEndpoints.saasPaymentsAdminTransactions}/$txnId/refund",
      data: {"amount": amount, "reason": reason},
    );
    if (!res.success) throw Exception(res.message);
  }

  // Audited Support Access Grants
  Future<List<SupportAccessGrantModel>> getSupportGrants() async {
    final res = await _dio.get<List<SupportAccessGrantModel>>(
      ApiEndpoints.sadminSupportGrants,
      fromJson: (json) => (json as List<dynamic>)
          .map((e) => SupportAccessGrantModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    return res.data ?? [];
  }

  Future<void> grantSupportAccess({required String reason, int durationMinutes = 60}) async {
    final res = await _dio.post<dynamic>(
      "${ApiEndpoints.sadminSupportGrants}/grant",
      data: {"reason": reason, "durationMinutes": durationMinutes},
    );
    if (!res.success) throw Exception(res.message);
  }

  Future<void> revokeSupportAccess(int grantId) async {
    final res = await _dio.post<dynamic>("${ApiEndpoints.sadminSupportGrants}/$grantId/revoke");
    if (!res.success) throw Exception(res.message);
  }

  Future<PlatformCommunicationConfigModel> getCommunicationConfig() async {
    final res = await _dio.get<PlatformCommunicationConfigModel>(
      ApiEndpoints.sadminCommunicationConfig,
      fromJson: (json) => PlatformCommunicationConfigModel.fromJson(json as Map<String, dynamic>),
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to load platform setup.");
    }
    return res.data!;
  }

  Future<PlatformCommunicationConfigModel> updateCommunicationConfig(Map<String, dynamic> payload) async {
    final res = await _dio.put<PlatformCommunicationConfigModel>(
      ApiEndpoints.sadminCommunicationConfig,
      data: payload,
      fromJson: (json) => PlatformCommunicationConfigModel.fromJson(json as Map<String, dynamic>),
    );
    if (!res.success || res.data == null) {
      throw Exception(res.message.isNotEmpty ? res.message : "Failed to save platform setup.");
    }
    return res.data!;
  }

  Future<String> testCommunicationChannel({
    required String channel,
    required String recipient,
    String? message,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.sadminCommunicationConfigTest,
      data: {
        "channel": channel,
        "recipient": recipient,
        "message": message,
      },
      fromJson: (json) => json as Map<String, dynamic>,
    );
    if (!res.success) {
      throw Exception(res.message.isNotEmpty ? res.message : "Test delivery failed.");
    }
    return res.data?["message"]?.toString() ?? res.message;
  }
}
