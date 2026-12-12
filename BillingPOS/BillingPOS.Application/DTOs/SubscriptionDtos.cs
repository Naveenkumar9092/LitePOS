using BillingPOS.Domain.Enums;

namespace BillingPOS.Application.DTOs;

public record SubscriptionPlanDto(
    long Id,
    string PlanCode,
    string PlanName,
    string? Description,
    SubscriptionPlanType PlanType,
    decimal MonthlyPrice,
    decimal YearlyPrice,
    int TrialDurationDays,
    int MaxCashierUsers,
    int MaxProducts,
    bool EnableBilling,
    bool EnableReports,
    bool EnableGst,
    bool EnablePrinterCustomization,
    bool EnableOfflinePos,
    int DisplayOrder,
    bool IsActive);

public record CreateSubscriptionPlanDto(
    string PlanCode,
    string PlanName,
    string? Description,
    SubscriptionPlanType PlanType,
    decimal MonthlyPrice,
    decimal YearlyPrice,
    int TrialDurationDays,
    int MaxCashierUsers,
    int MaxProducts,
    bool EnableBilling = true,
    bool EnableReports = true,
    bool EnableGst = true,
    bool EnablePrinterCustomization = true,
    bool EnableOfflinePos = true,
    int DisplayOrder = 1);

public record UpdateSubscriptionPlanDto(
    string PlanName,
    string? Description,
    SubscriptionPlanType PlanType,
    decimal MonthlyPrice,
    decimal YearlyPrice,
    int TrialDurationDays,
    int MaxCashierUsers,
    int MaxProducts,
    bool EnableBilling,
    bool EnableReports,
    bool EnableGst,
    bool EnablePrinterCustomization,
    bool EnableOfflinePos,
    int DisplayOrder,
    bool IsActive);

public record TenantSubscriptionDto(
    long Id,
    long CompanyId,
    string CompanyName,
    string? TenantCode,
    long PlanId,
    string PlanCode,
    string PlanName,
    TenantStatus Status,
    SubscriptionBillingCycle BillingCycle,
    DateTime StartsAtUtc,
    DateTime? TrialEndsAtUtc,
    DateTime CurrentPeriodStartUtc,
    DateTime CurrentPeriodEndUtc,
    DateTime? NextRenewalAtUtc,
    DateTime? GraceEndsAtUtc,
    bool AutoRenew,
    int RemainingTrialDays,
    int RemainingPeriodDays,
    int MaxCashierUsers,
    int CurrentCashierUsers,
    int MaxProducts,
    int CurrentProducts,
    bool EnableBilling,
    bool EnableReports,
    bool EnableGst,
    bool EnablePrinterCustomization,
    bool EnableOfflinePos,
    string? Notes);

public record SubscriptionInvoiceDto(
    long Id,
    string InvoiceNumber,
    long CompanyId,
    long SubscriptionId,
    long? SaaSPaymentTransactionId,
    string PlanName,
    SubscriptionBillingCycle BillingCycle,
    decimal Subtotal,
    decimal TaxAmount,
    decimal TotalAmount,
    string CurrencyCode,
    DateTime BillingPeriodStartUtc,
    DateTime BillingPeriodEndUtc,
    SubscriptionInvoiceStatus Status,
    DateTime IssuedAtUtc,
    DateTime? PaidAtUtc,
    string? Notes);

public record AssignTenantPlanDto(
    long PlanId,
    SubscriptionBillingCycle BillingCycle,
    bool IssuePaidInvoice = true,
    string? Reason = null);

public record SelectTenantPlanDto(
    long PlanId,
    SubscriptionBillingCycle BillingCycle);

public record ExtendTrialDto(
    int ExtraDays,
    string Reason);

public record UpdateTenantSubscriptionStatusDto(
    TenantStatus Status,
    string? Reason = null);

public record SubscriptionEntitlementsDto(
    bool HasSubscription,
    TenantStatus EffectiveStatus,
    bool IsWithinGracePeriod,
    bool CanWriteData,
    int MaxCashierUsers,
    int MaxProducts,
    bool EnableBilling,
    bool EnableReports,
    bool EnableGst,
    bool EnablePrinterCustomization,
    bool EnableOfflinePos);

public record LifecycleSweepResultDto(
    int TrialsExpired,
    int SubscriptionsMarkedRenewalDue,
    int SubscriptionsExpired,
    int RemindersMarked);
