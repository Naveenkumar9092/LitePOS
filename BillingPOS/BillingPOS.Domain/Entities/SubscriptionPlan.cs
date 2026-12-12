using BillingPOS.Domain.Enums;

namespace BillingPOS.Domain.Entities;

public class SubscriptionPlan : AuditableEntity<long>
{
    public string PlanCode { get; set; } = string.Empty;
    public string PlanName { get; set; } = string.Empty;
    public string? Description { get; set; }
    public SubscriptionPlanType PlanType { get; set; } = SubscriptionPlanType.Monthly;
    public decimal MonthlyPrice { get; set; }
    public decimal YearlyPrice { get; set; }
    public int TrialDurationDays { get; set; } = 14;
    public int MaxCashierUsers { get; set; } = 3;
    public int MaxProducts { get; set; } = 250;
    public bool EnableBilling { get; set; } = true;
    public bool EnableReports { get; set; } = true;
    public bool EnableGst { get; set; } = true;
    public bool EnablePrinterCustomization { get; set; } = true;
    public bool EnableOfflinePos { get; set; } = true;
    public int DisplayOrder { get; set; } = 1;

    public virtual ICollection<TenantSubscription> Subscriptions { get; set; } = new List<TenantSubscription>();
}
