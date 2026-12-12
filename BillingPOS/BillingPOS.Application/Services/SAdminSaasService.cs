using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace BillingPOS.Application.Services;

public class SAdminSaasService : ISAdminSaasService
{
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<TenantSubscription> _subscriptionRepository;
    private readonly IRepository<SaaSPaymentTransaction> _saasPaymentRepository;
    private readonly IRepository<SupportAccessGrant> _supportGrantRepository;
    private readonly ICurrentUserService _currentUserService;
    private readonly IDateTimeService _dateTimeService;
    private readonly IUnitOfWork _unitOfWork;
    private readonly ISAdminMonitoringService? _monitoringService;
    private readonly IMemoryCache? _cache;

    public SAdminSaasService(
        IRepository<Company> companyRepository,
        IRepository<TenantSubscription> subscriptionRepository,
        IRepository<SaaSPaymentTransaction> saasPaymentRepository,
        IRepository<SupportAccessGrant> supportGrantRepository,
        ICurrentUserService currentUserService,
        IDateTimeService dateTimeService,
        IUnitOfWork unitOfWork,
        ISAdminMonitoringService? monitoringService = null,
        IMemoryCache? cache = null)
    {
        _companyRepository = companyRepository;
        _subscriptionRepository = subscriptionRepository;
        _saasPaymentRepository = saasPaymentRepository;
        _supportGrantRepository = supportGrantRepository;
        _currentUserService = currentUserService;
        _dateTimeService = dateTimeService;
        _unitOfWork = unitOfWork;
        _monitoringService = monitoringService;
        _cache = cache;
    }

    private bool IsSAdmin => string.Equals(_currentUserService.Role, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase);

    public async Task<ApiResponse<SAdminSaasOverviewDto>> GetSaasOverviewAsync(CancellationToken cancellationToken = default)
    {
        var now = _dateTimeService.UtcNow;
        var next7Days = now.AddDays(7);

        var companies = await _companyRepository.Query().AsNoTracking().ToListAsync(cancellationToken);
        var subscriptions = await _subscriptionRepository.Query()
            .IgnoreQueryFilters()
            .Include(s => s.Plan)
            .AsNoTracking()
            .Where(s => s.IsActive)
            .ToListAsync(cancellationToken);

        var latestByCompany = subscriptions
            .GroupBy(s => s.CompanyId)
            .ToDictionary(
                g => g.Key,
                g => g.OrderByDescending(x => x.CreatedAtUtc).ThenByDescending(x => x.Id).First());

        int activeCount = 0;
        int trialCount = 0;
        int expiredCount = 0;
        int suspendedCount = 0;
        int upcomingRenewals = 0;
        decimal mrr = 0m;

        foreach (var company in companies)
        {
            latestByCompany.TryGetValue(company.Id, out var sub);
            var status = !company.IsActive ? TenantStatus.Suspended : (sub?.Status ?? company.TenantStatus);

            switch (status)
            {
                case TenantStatus.Active:
                case TenantStatus.RenewalDue:
                    activeCount++;
                    if (sub?.Plan != null)
                    {
                        mrr += sub.BillingCycle == SubscriptionBillingCycle.Yearly
                            ? Math.Round(sub.Plan.YearlyPrice / 12m, 2)
                            : sub.Plan.MonthlyPrice;
                    }
                    if (sub != null && sub.CurrentPeriodEndUtc >= now && sub.CurrentPeriodEndUtc <= next7Days)
                    {
                        upcomingRenewals++;
                    }
                    break;
                case TenantStatus.TrialActive:
                    trialCount++;
                    if (sub?.TrialEndsAtUtc != null && sub.TrialEndsAtUtc >= now && sub.TrialEndsAtUtc <= next7Days)
                    {
                        upcomingRenewals++;
                    }
                    break;
                case TenantStatus.Expired:
                    expiredCount++;
                    break;
                case TenantStatus.Suspended:
                    suspendedCount++;
                    break;
            }
        }

        // Strictly isolated from POS customer Payments — sums SaaSPaymentTransactions only
        var saasTxns = await _saasPaymentRepository.Query()
            .IgnoreQueryFilters()
            .AsNoTracking()
            .Where(t => t.Status == SaasPaymentStatus.Succeeded || t.Status == SaasPaymentStatus.Refunded)
            .ToListAsync(cancellationToken);

        var totalRevenue = saasTxns.Sum(t =>
            t.Status == SaasPaymentStatus.Succeeded
                ? t.Amount
                : Math.Max(0m, t.Amount - (t.RefundedAmount ?? t.Amount)));

        var arr = Math.Round(mrr * 12m, 2);

        return ApiResponse<SAdminSaasOverviewDto>.Ok(new SAdminSaasOverviewDto(
            TotalTenants: companies.Count,
            ActiveTenants: activeCount,
            TrialTenants: trialCount,
            ExpiredSubscriptions: expiredCount,
            SuspendedTenants: suspendedCount,
            TotalSubscriptionRevenue: totalRevenue,
            MonthlyRecurringRevenue: Math.Round(mrr, 2),
            AnnualRecurringRevenue: arr,
            UpcomingRenewalsCount: upcomingRenewals));
    }

    public async Task<ApiResponse<List<SupportAccessGrantDto>>> GetSupportAccessGrantsAsync(CancellationToken cancellationToken = default)
    {
        var query = _supportGrantRepository.Query()
            .Include(g => g.Company)
            .AsNoTracking();

        if (!IsSAdmin)
        {
            var companyId = _currentUserService.CompanyId;
            if (!companyId.HasValue || companyId.Value <= 0)
            {
                return ApiResponse<List<SupportAccessGrantDto>>.Fail("Authenticated tenant context is required.");
            }
            query = query.Where(g => g.CompanyId == companyId.Value);
        }

        var now = _dateTimeService.UtcNow;
        var list = await query
            .OrderByDescending(g => g.CreatedAtUtc)
            .ToListAsync(cancellationToken);

        return ApiResponse<List<SupportAccessGrantDto>>.Ok(list.Select(g => new SupportAccessGrantDto(
            g.Id,
            g.CompanyId,
            g.Company?.CompanyName ?? $"Tenant #{g.CompanyId}",
            g.GrantedByUserId,
            g.SAdminUserId,
            g.Reason,
            g.ExpiresAtUtc,
            g.RevokedAtUtc,
            g.IsActive && g.RevokedAtUtc == null && g.ExpiresAtUtc > now)).ToList());
    }

    public async Task<ApiResponse<SupportAccessGrantDto>> GrantSupportAccessAsync(GrantSupportAccessDto dto, CancellationToken cancellationToken = default)
    {
        var companyId = _currentUserService.CompanyId ?? 0;
        var userId = _currentUserService.UserId ?? 0;
        if (companyId <= 0 || userId <= 0)
        {
            return ApiResponse<SupportAccessGrantDto>.Fail("Authenticated Tenant Admin context is required.");
        }
        if (string.IsNullOrWhiteSpace(dto.Reason))
        {
            return ApiResponse<SupportAccessGrantDto>.Fail("Support reason is required.");
        }

        var duration = Math.Clamp(dto.DurationMinutes, 15, 24 * 60);
        var now = _dateTimeService.UtcNow;
        var expiresAt = now.AddMinutes(duration);

        var company = await _companyRepository.GetByIdAsync(companyId, cancellationToken);
        if (company == null)
        {
            return ApiResponse<SupportAccessGrantDto>.Fail("Tenant company not found.");
        }

        var grant = new SupportAccessGrant
        {
            CompanyId = companyId,
            GrantedByUserId = userId,
            Reason = dto.Reason.Trim(),
            ExpiresAtUtc = expiresAt,
            IsActive = true
        };

        await _supportGrantRepository.AddAsync(grant, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "SupportAccessGranted",
                "SupportAccessGrant",
                grant.Id.ToString(),
                companyId,
                null,
                null,
                $"DurationMinutes={duration}, ExpiresAt={expiresAt:O}, Reason={grant.Reason}",
                cancellationToken);
        }

        return ApiResponse<SupportAccessGrantDto>.Ok(new SupportAccessGrantDto(
            grant.Id,
            grant.CompanyId,
            company.CompanyName,
            grant.GrantedByUserId,
            grant.SAdminUserId,
            grant.Reason,
            grant.ExpiresAtUtc,
            grant.RevokedAtUtc,
            true), "Time-boxed support access granted.");
    }

    public async Task<ApiResponse<SupportAccessGrantDto>> RevokeSupportAccessAsync(long grantId, CancellationToken cancellationToken = default)
    {
        var grant = await _supportGrantRepository.Query()
            .Include(g => g.Company)
            .FirstOrDefaultAsync(g => g.Id == grantId, cancellationToken);

        if (grant == null)
        {
            return ApiResponse<SupportAccessGrantDto>.Fail("Support access grant not found.");
        }
        if (!IsSAdmin && _currentUserService.CompanyId != grant.CompanyId)
        {
            return ApiResponse<SupportAccessGrantDto>.Fail("Access denied to revoke another tenant's support grant.");
        }

        grant.RevokedAtUtc = _dateTimeService.UtcNow;
        grant.IsActive = false;
        _supportGrantRepository.Update(grant);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "SupportAccessRevoked",
                "SupportAccessGrant",
                grant.Id.ToString(),
                grant.CompanyId,
                null,
                "Active",
                "Revoked",
                cancellationToken);
        }

        return ApiResponse<SupportAccessGrantDto>.Ok(new SupportAccessGrantDto(
            grant.Id,
            grant.CompanyId,
            grant.Company?.CompanyName ?? $"Tenant #{grant.CompanyId}",
            grant.GrantedByUserId,
            grant.SAdminUserId,
            grant.Reason,
            grant.ExpiresAtUtc,
            grant.RevokedAtUtc,
            false), "Support access revoked.");
    }

    public async Task<ApiResponse<TenantRetentionResultDto>> ArchiveTenantWithRetentionAsync(
        long companyId,
        string reason,
        CancellationToken cancellationToken = default)
    {
        var company = await _companyRepository.GetByIdAsync(companyId, cancellationToken);
        if (company == null)
        {
            return ApiResponse<TenantRetentionResultDto>.Fail("Tenant company not found.");
        }

        var now = _dateTimeService.UtcNow;
        company.IsActive = false;
        company.TenantStatus = TenantStatus.Cancelled;
        company.UpdatedAtUtc = now;
        _companyRepository.Update(company);

        var subs = await _subscriptionRepository.Query()
            .IgnoreQueryFilters()
            .Where(s => s.CompanyId == companyId && s.IsActive)
            .ToListAsync(cancellationToken);

        foreach (var sub in subs)
        {
            sub.Status = TenantStatus.Cancelled;
            sub.CancelledAtUtc = now;
            sub.CancellationReason = string.IsNullOrWhiteSpace(reason) ? "Archived under retention policy" : reason.Trim();
            sub.AutoRenew = false;
            _subscriptionRepository.Update(sub);
        }

        await _unitOfWork.SaveChangesAsync(cancellationToken);

        _cache?.Remove($"tenant_status_{companyId}");
        _cache?.Remove($"subscription_entitlements_{companyId}");
        _cache?.Remove($"company_profile_{companyId}");

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "TenantArchivedWithRetention",
                "Company",
                companyId.ToString(),
                companyId,
                null,
                "Active",
                $"Cancelled/Archived (financial invoices & audit logs retained): {reason}",
                cancellationToken);
        }

        return ApiResponse<TenantRetentionResultDto>.Ok(new TenantRetentionResultDto(
            CompanyId: company.Id,
            CompanyName: company.CompanyName,
            Archived: true,
            ArchivedAtUtc: now,
            RetentionPolicyNote: "Tenant deactivated cleanly; financial invoices, GST records, and SaaS billing ledgers retained per compliance policy."),
            "Tenant archived under retention policy.");
    }
}
