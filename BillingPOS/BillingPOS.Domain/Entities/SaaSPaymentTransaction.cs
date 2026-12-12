using BillingPOS.Domain.Enums;

namespace BillingPOS.Domain.Entities;

/// <summary>
/// Platform-level SaaS subscription payment record, completely isolated from tenant customer POS Payments.
/// </summary>
public class SaaSPaymentTransaction : AuditableEntity<long>
{
    public long CompanyId { get; set; }
    public long? SubscriptionId { get; set; }
    public long PlanId { get; set; }
    public SubscriptionBillingCycle BillingCycle { get; set; } = SubscriptionBillingCycle.Monthly;
    public SaasGatewayProvider GatewayProvider { get; set; } = SaasGatewayProvider.Sandbox;
    public string GatewayOrderId { get; set; } = string.Empty;
    public string? GatewayPaymentId { get; set; }
    public string? GatewaySignature { get; set; }
    public string IdempotencyKey { get; set; } = string.Empty;
    public decimal Amount { get; set; }
    public string CurrencyCode { get; set; } = "INR";
    public SaasPaymentStatus Status { get; set; } = SaasPaymentStatus.Initiated;
    public string? FailureReason { get; set; }
    public string? RefundReference { get; set; }
    public decimal? RefundedAmount { get; set; }
    public DateTime? RefundedAtUtc { get; set; }
    public DateTime? PaidAtUtc { get; set; }

    public virtual Company? Company { get; set; }
    public virtual TenantSubscription? Subscription { get; set; }
    public virtual SubscriptionPlan? Plan { get; set; }
}
