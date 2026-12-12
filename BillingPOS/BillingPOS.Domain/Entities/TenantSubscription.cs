using BillingPOS.Domain.Enums;

namespace BillingPOS.Domain.Entities;

public class TenantSubscription : AuditableEntity<long>
{
    public long CompanyId { get; set; }
    public long PlanId { get; set; }
    public TenantStatus Status { get; set; } = TenantStatus.TrialActive;
    public SubscriptionBillingCycle BillingCycle { get; set; } = SubscriptionBillingCycle.Trial;
    public DateTime StartsAtUtc { get; set; }
    public DateTime? TrialEndsAtUtc { get; set; }
    public DateTime CurrentPeriodStartUtc { get; set; }
    public DateTime CurrentPeriodEndUtc { get; set; }
    public DateTime? NextRenewalAtUtc { get; set; }
    public DateTime? GraceEndsAtUtc { get; set; }
    public DateTime? RenewalReminderSentAtUtc { get; set; }
    public DateTime? CancelledAtUtc { get; set; }
    public string? CancellationReason { get; set; }
    public bool AutoRenew { get; set; } = true;

    // Snapshotted configurable limits & features at activation time
    public int MaxCashierUsersSnapshot { get; set; } = 3;
    public int MaxProductsSnapshot { get; set; } = 250;
    public bool EnableBillingSnapshot { get; set; } = true;
    public bool EnableReportsSnapshot { get; set; } = true;
    public bool EnableGstSnapshot { get; set; } = true;
    public bool EnablePrinterCustomizationSnapshot { get; set; } = true;
    public bool EnableOfflinePosSnapshot { get; set; } = true;
    public string? Notes { get; set; }

    public virtual Company? Company { get; set; }
    public virtual SubscriptionPlan? Plan { get; set; }
    public virtual ICollection<SubscriptionInvoice> Invoices { get; set; } = new List<SubscriptionInvoice>();
}
