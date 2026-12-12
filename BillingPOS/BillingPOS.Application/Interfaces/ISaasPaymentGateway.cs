using BillingPOS.Application.DTOs;
using BillingPOS.Domain.Enums;

namespace BillingPOS.Application.Interfaces;

public record GatewayOrderResult(
    bool Success,
    string GatewayOrderId,
    string? PublicKey,
    string? ErrorMessage = null);

public record GatewayRefundResult(
    bool Success,
    string? RefundReference,
    string? ErrorMessage = null);

public interface ISaasPaymentGateway
{
    SaasGatewayProvider Provider { get; }
    Task<GatewayOrderResult> CreateOrderAsync(decimal amount, string currency, string receiptRef, CancellationToken cancellationToken = default);
    bool VerifyPaymentSignature(string gatewayOrderId, string gatewayPaymentId, string signature);
    bool VerifyWebhookSignature(string rawPayload, string signatureHeader);
    Task<GatewayRefundResult> RefundPaymentAsync(string gatewayPaymentId, decimal amount, string reason, CancellationToken cancellationToken = default);
}

public interface ISaasPaymentService
{
    Task<ApiResponse<SaasCheckoutSessionDto>> InitiateCheckoutAsync(InitiateSaasCheckoutDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> VerifyAndActivateAsync(VerifySaasPaymentDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<SaasPaymentTransactionDto>> RecordFailureAsync(RecordSaasPaymentFailureDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<SaasWebhookProcessResultDto>> ProcessWebhookAsync(SaasGatewayProvider provider, string rawPayload, string signatureHeader, CancellationToken cancellationToken = default);
    Task<ApiResponse<SaasPaymentTransactionDto>> RefundTransactionAsync(long transactionId, RefundSaasPaymentDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<List<SaasPaymentTransactionDto>>> GetMyPaymentHistoryAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<List<SaasPaymentTransactionDto>>> GetAllTransactionsAsync(long? companyId = null, SaasPaymentStatus? status = null, CancellationToken cancellationToken = default);
}
