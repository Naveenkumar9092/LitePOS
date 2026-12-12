using BillingPOS.Domain.Enums;

namespace BillingPOS.Application.DTOs;

public record InitiateSaasCheckoutDto(
    long PlanId,
    SubscriptionBillingCycle BillingCycle,
    SaasGatewayProvider Provider = SaasGatewayProvider.Sandbox,
    string? IdempotencyKey = null);

public record SaasCheckoutSessionDto(
    long TransactionId,
    long CompanyId,
    long PlanId,
    string PlanName,
    SubscriptionBillingCycle BillingCycle,
    SaasGatewayProvider Provider,
    string GatewayOrderId,
    string IdempotencyKey,
    decimal Amount,
    string CurrencyCode,
    string? PublicCheckoutKey,
    SaasPaymentStatus Status);

public record VerifySaasPaymentDto(
    long TransactionId,
    string GatewayOrderId,
    string GatewayPaymentId,
    string GatewaySignature);

public record RecordSaasPaymentFailureDto(
    long TransactionId,
    string FailureReason);

public record RefundSaasPaymentDto(
    decimal? Amount,
    string Reason);

public record SaasPaymentTransactionDto(
    long Id,
    long CompanyId,
    string CompanyName,
    long? SubscriptionId,
    long PlanId,
    string PlanName,
    SubscriptionBillingCycle BillingCycle,
    SaasGatewayProvider GatewayProvider,
    string GatewayOrderId,
    string? GatewayPaymentId,
    string IdempotencyKey,
    decimal Amount,
    string CurrencyCode,
    SaasPaymentStatus Status,
    string? FailureReason,
    string? RefundReference,
    decimal? RefundedAmount,
    DateTime? RefundedAtUtc,
    DateTime? PaidAtUtc,
    DateTime CreatedAtUtc);

public record SaasWebhookProcessResultDto(
    bool Accepted,
    bool IsDuplicate,
    string EventId,
    string EventType,
    string Message);
