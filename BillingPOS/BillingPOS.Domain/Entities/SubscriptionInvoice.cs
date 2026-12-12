using BillingPOS.Domain.Enums;

namespace BillingPOS.Domain.Entities;

/// <summary>
/// Platform-level SaaS subscription invoice (completely isolated from tenant POS customer invoices).
/// </summary>
public class SubscriptionInvoice : AuditableEntity<long>
{
    public string InvoiceNumber { get; set; } = string.Empty;
    public long CompanyId { get; set; }
    public long SubscriptionId { get; set; }
    public long? SaaSPaymentTransactionId { get; set; }
    public string PlanNameSnapshot { get; set; } = string.Empty;
    public SubscriptionBillingCycle BillingCycle { get; set; } = SubscriptionBillingCycle.Monthly;
    public decimal Subtotal { get; set; }
    public decimal TaxAmount { get; set; }
    public decimal TotalAmount { get; set; }
    public string CurrencyCode { get; set; } = "INR";
    public DateTime BillingPeriodStartUtc { get; set; }
    public DateTime BillingPeriodEndUtc { get; set; }
    public SubscriptionInvoiceStatus Status { get; set; } = SubscriptionInvoiceStatus.Issued;
    public DateTime IssuedAtUtc { get; set; }
    public DateTime? PaidAtUtc { get; set; }
    public string? Notes { get; set; }

    public virtual Company? Company { get; set; }
    public virtual TenantSubscription? Subscription { get; set; }
}
