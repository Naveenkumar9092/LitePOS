namespace BillingPOS.Application.DTOs;

public record SAdminSaasOverviewDto(
    int TotalTenants,
    int ActiveTenants,
    int TrialTenants,
    int ExpiredSubscriptions,
    int SuspendedTenants,
    decimal TotalSubscriptionRevenue,
    decimal MonthlyRecurringRevenue,
    decimal AnnualRecurringRevenue,
    int UpcomingRenewalsCount);

public record GrantSupportAccessDto(
    string Reason,
    int DurationMinutes = 60);

public record SupportAccessGrantDto(
    long Id,
    long CompanyId,
    string CompanyName,
    long GrantedByUserId,
    long? SAdminUserId,
    string Reason,
    DateTime ExpiresAtUtc,
    DateTime? RevokedAtUtc,
    bool IsActive);

public record TenantRetentionResultDto(
    long CompanyId,
    string CompanyName,
    bool Archived,
    DateTime ArchivedAtUtc,
    string RetentionPolicyNote);

public record TenantDataExportDto(
    DateTime ExportedAtUtc,
    CompanyProfileDto CompanyProfile,
    TenantSubscriptionDto? ActiveSubscription,
    int TotalInvoicesCount,
    int TotalCustomersCount,
    int TotalProductsCount,
    List<SubscriptionInvoiceDto> SubscriptionInvoices);
