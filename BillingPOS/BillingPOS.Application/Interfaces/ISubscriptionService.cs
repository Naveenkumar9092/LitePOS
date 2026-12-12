using BillingPOS.Application.DTOs;
using BillingPOS.Domain.Enums;

namespace BillingPOS.Application.Interfaces;

public interface ISubscriptionService
{
    Task<List<SubscriptionPlanDto>> GetPlansAsync(bool activeOnly = true, CancellationToken cancellationToken = default);
    Task<SubscriptionPlanDto?> GetPlanByIdAsync(long id, CancellationToken cancellationToken = default);
    Task<ApiResponse<SubscriptionPlanDto>> CreatePlanAsync(CreateSubscriptionPlanDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<SubscriptionPlanDto>> UpdatePlanAsync(long id, UpdateSubscriptionPlanDto dto, CancellationToken cancellationToken = default);

    Task<ApiResponse<TenantSubscriptionDto>> GetMySubscriptionAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> GetTenantSubscriptionByCompanyIdAsync(long companyId, CancellationToken cancellationToken = default);
    Task<ApiResponse<List<TenantSubscriptionDto>>> GetAllTenantSubscriptionsAsync(TenantStatus? status = null, string? search = null, CancellationToken cancellationToken = default);
    Task<ApiResponse<List<SubscriptionInvoiceDto>>> GetMySubscriptionInvoicesAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<List<SubscriptionInvoiceDto>>> GetTenantSubscriptionInvoicesAsync(long companyId, CancellationToken cancellationToken = default);

    Task<ApiResponse<TenantSubscriptionDto>> StartTrialForTenantAsync(long companyId, long? planId = null, CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> SelectPlanAsTenantAsync(SelectTenantPlanDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> AssignPlanBySAdminAsync(long companyId, AssignTenantPlanDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> ActivatePaidSubscriptionAsync(
        long companyId,
        long planId,
        SubscriptionBillingCycle cycle,
        long saasPaymentTransactionId,
        decimal paidAmount,
        CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> ExtendTrialAsync(long companyId, ExtendTrialDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantSubscriptionDto>> UpdateSubscriptionStatusAsync(long companyId, UpdateTenantSubscriptionStatusDto dto, CancellationToken cancellationToken = default);

    Task<SubscriptionEntitlementsDto> GetEntitlementsAsync(long companyId, CancellationToken cancellationToken = default);
    Task<ApiResponse> EnsureCanAddCashierAsync(long companyId, CancellationToken cancellationToken = default);
    Task<ApiResponse> EnsureCanAddProductAsync(long companyId, CancellationToken cancellationToken = default);
    Task<ApiResponse> EnsureFeatureEnabledAsync(long companyId, string featureKey, CancellationToken cancellationToken = default);

    Task<LifecycleSweepResultDto> ProcessLifecycleAndRemindersAsync(CancellationToken cancellationToken = default);
}
