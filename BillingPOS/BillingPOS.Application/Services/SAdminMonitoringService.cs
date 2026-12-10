using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace BillingPOS.Application.Services;

public class SAdminMonitoringService : ISAdminMonitoringService
{
    private readonly IRepository<PosApplication> _appRepository;
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<Shop> _shopRepository;
    private readonly IRepository<Device, string> _deviceRepository;
    private readonly IRepository<SyncAuditLog> _syncLogRepository;
    private readonly IRepository<LoginAuditLog> _loginLogRepository;
    private readonly IRepository<UserSession> _sessionRepository;
    private readonly IRepository<PlatformAuditLog> _auditLogRepository;
    private readonly IRepository<ShopPreference> _preferenceRepository;
    private readonly IHealthCheckService _healthCheckService;
    private readonly IApiTelemetryTracker _telemetryTracker;
    private readonly ICurrentUserService _currentUserService;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IBackgroundJobStatusTracker? _jobTracker;
    private static readonly DateTime ProcessStartUtc = DateTime.UtcNow;

    public SAdminMonitoringService(
        IRepository<PosApplication> appRepository,
        IRepository<Company> companyRepository,
        IRepository<Shop> shopRepository,
        IRepository<Device, string> deviceRepository,
        IRepository<SyncAuditLog> syncLogRepository,
        IRepository<LoginAuditLog> loginLogRepository,
        IRepository<UserSession> sessionRepository,
        IRepository<PlatformAuditLog> auditLogRepository,
        IRepository<ShopPreference> preferenceRepository,
        IHealthCheckService healthCheckService,
        IApiTelemetryTracker telemetryTracker,
        ICurrentUserService currentUserService,
        IUnitOfWork unitOfWork,
        IBackgroundJobStatusTracker? jobTracker = null)
    {
        _appRepository = appRepository;
        _companyRepository = companyRepository;
        _shopRepository = shopRepository;
        _deviceRepository = deviceRepository;
        _syncLogRepository = syncLogRepository;
        _loginLogRepository = loginLogRepository;
        _sessionRepository = sessionRepository;
        _auditLogRepository = auditLogRepository;
        _preferenceRepository = preferenceRepository;
        _healthCheckService = healthCheckService;
        _telemetryTracker = telemetryTracker;
        _currentUserService = currentUserService;
        _unitOfWork = unitOfWork;
        _jobTracker = jobTracker;
    }

    public async Task<ApiResponse<SAdminPlatformMonitoringOverviewDto>> GetOverviewAsync(CancellationToken cancellationToken = default)
    {
        // 1. Application Monitoring
        var apps = await _appRepository.Query().AsNoTracking().ToListAsync(cancellationToken);
        var companies = await _companyRepository.Query().AsNoTracking().ToListAsync(cancellationToken);
        var shops = await _shopRepository.Query().AsNoTracking().ToListAsync(cancellationToken);

        var appDtos = apps.Select(a => new ApplicationMonitoringItemDto(
            AppId: a.Id,
            AppName: a.AppName,
            AppCode: a.AppCode,
            IsActive: a.IsActive,
            Version: AppConstants.AppVersion,
            CompanyCount: companies.Count(c => c.AppId == a.Id)
        )).ToList();

        // 2. Company & Branch Monitoring
        var companySummaries = companies.Select(c =>
        {
            var companyBranches = shops.Where(s => s.CompanyId == c.Id).ToList();
            return new CompanyOperationalSummaryDto(
                CompanyId: c.Id,
                CompanyName: c.CompanyName,
                IsActive: c.IsActive,
                TotalBranches: companyBranches.Count,
                ActiveBranches: companyBranches.Count(b => b.IsActive),
                InactiveBranches: companyBranches.Count(b => !b.IsActive)
            );
        }).ToList();

        var companyBranchMonitoring = new CompanyBranchMonitoringDto(
            TotalCompanies: companies.Count,
            ActiveCompanies: companies.Count(c => c.IsActive),
            InactiveCompanies: companies.Count(c => !c.IsActive),
            TotalBranches: shops.Count,
            ActiveBranches: shops.Count(s => s.IsActive),
            InactiveBranches: shops.Count(s => !s.IsActive),
            Companies: companySummaries
        );

        // 3. Synchronization Monitoring
        var devices = await _deviceRepository.Query().AsNoTracking().ToListAsync(cancellationToken);
        var recentSyncLogs = await _syncLogRepository.Query().AsNoTracking()
            .OrderByDescending(s => s.StartedAtUtc)
            .Take(15)
            .Select(s => new SyncAuditLogDto(
                s.Id,
                s.DeviceId,
                s.SyncType,
                s.Status,
                s.RecordsPushed,
                s.RecordsPulled,
                s.ConflictsCount,
                s.ErrorDetails,
                s.StartedAtUtc,
                s.CompletedAtUtc,
                s.DurationMs
            ))
            .ToListAsync(cancellationToken);

        var lastSuccessSync = devices
            .Where(d => d.LastSyncTimeUtc.HasValue)
            .OrderByDescending(d => d.LastSyncTimeUtc)
            .FirstOrDefault()?.LastSyncTimeUtc;

        var pendingInvoices = await _unitOfWork.Repository<Invoice>().Query().AsNoTracking()
            .CountAsync(i => i.SyncStatus == SyncStatus.Pending, cancellationToken);

        var syncMonitoring = new SyncMonitoringDto(
            TotalDevices: devices.Count,
            OnlineDevices: devices.Count(d => d.IsOnline),
            OfflineDevices: devices.Count(d => !d.IsOnline),
            PendingSyncCount: pendingInvoices,
            FailedSyncCount: devices.Sum(d => d.SyncFailuresCount),
            LastSuccessfulSyncUtc: lastSuccessSync,
            Devices: devices.Select(d => new DeviceStatusDto(
                d.Id,
                d.DeviceName,
                d.AppVersion,
                d.IsOnline,
                d.LastSyncTimeUtc,
                d.SyncFailuresCount,
                d.RegisteredAtUtc
            )).ToList(),
            RecentSyncLogs: recentSyncLogs
        );

        // 4. API Monitoring
        var apiHealth = _telemetryTracker.GetSnapshot();

        // 5. System Monitoring
        var health = await _healthCheckService.GetHealthStatusAsync(cancellationToken);
        var lastBackup = await _preferenceRepository.Query().AsNoTracking()
            .Where(p => p.LastBackupUtc.HasValue)
            .OrderByDescending(p => p.LastBackupUtc)
            .Select(p => p.LastBackupUtc)
            .FirstOrDefaultAsync(cancellationToken);

        var uptime = DateTime.UtcNow - ProcessStartUtc;
        var alerts = new List<string>();
        if (!health.DatabaseConnected) alerts.Add("Database connectivity degraded.");
        if (apiHealth.FailedRequests > 0) alerts.Add($"{apiHealth.FailedRequests} failed API request(s) recorded since startup.");
        if (syncMonitoring.FailedSyncCount > 0) alerts.Add($"{syncMonitoring.FailedSyncCount} device sync failure(s) detected.");
        if (companyBranchMonitoring.InactiveBranches > 0) alerts.Add($"{companyBranchMonitoring.InactiveBranches} branch(es) currently inactive.");

        var systemMonitoring = new SystemMonitoringDto(
            DatabaseConnected: health.DatabaseConnected,
            DatabaseProvider: health.DatabaseProvider,
            Environment: health.Environment,
            Version: health.Version,
            Uptime: $"{(int)uptime.TotalHours}h {uptime.Minutes}m",
            ServerTimeUtc: health.ServerTimeUtc,
            LastBackupUtc: lastBackup,
            BackgroundJobStatus: _jobTracker?.GetSnapshot().Status ?? "Not Configured",
            Alerts: alerts
        );

        var overview = new SAdminPlatformMonitoringOverviewDto(
            Applications: appDtos,
            CompanyBranch: companyBranchMonitoring,
            Synchronization: syncMonitoring,
            ApiHealth: apiHealth,
            SystemHealth: systemMonitoring
        );

        return ApiResponse<SAdminPlatformMonitoringOverviewDto>.Ok(overview);
    }

    public async Task<ApiResponse<List<LoginHistoryItemDto>>> GetLoginHistoryAsync(int limit = 50, CancellationToken cancellationToken = default)
    {
        var safeLimit = Math.Clamp(limit, 1, 200);
        var logs = await _loginLogRepository.Query().AsNoTracking()
            .Include(l => l.User)
            .ThenInclude(u => u!.Role)
            .OrderByDescending(l => l.AttemptedAtUtc)
            .Take(safeLimit)
            .ToListAsync(cancellationToken);

        var userIds = logs.Where(l => l.UserId.HasValue).Select(l => l.UserId!.Value).Distinct().ToList();
        var latestSessions = await _sessionRepository.Query().AsNoTracking()
            .Where(s => userIds.Contains(s.UserId))
            .OrderByDescending(s => s.StartedAtUtc)
            .ToListAsync(cancellationToken);

        var sessionByUser = latestSessions
            .GroupBy(s => s.UserId)
            .ToDictionary(g => g.Key, g => g.First());

        var result = logs.Select(l =>
        {
            UserSession? session = l.UserId.HasValue && sessionByUser.TryGetValue(l.UserId.Value, out var s) ? s : null;
            var sessionStatus = !l.IsSuccess
                ? "Failed"
                : session == null
                    ? "Ended"
                    : session.IsRevoked
                        ? "Logged Out"
                        : (session.ExpiresAtUtc < DateTime.UtcNow ? "Expired" : "Active");

            return new LoginHistoryItemDto(
                Id: l.Id,
                UserId: l.UserId,
                Username: l.UsernameAttempted,
                UserRole: l.User?.Role?.Name ?? "Unknown",
                CompanyId: l.User?.CompanyId,
                BranchId: l.User?.ShopId,
                LoginAtUtc: l.AttemptedAtUtc,
                LogoutOrExpiryAtUtc: session?.IsRevoked == true ? session.LastActivityAtUtc : session?.ExpiresAtUtc,
                IpAddress: l.IpAddress,
                DeviceId: l.DeviceId,
                UserAgent: l.UserAgent,
                IsSuccess: l.IsSuccess,
                FailureReason: l.FailureReason,
                SessionStatus: sessionStatus
            );
        }).ToList();

        return ApiResponse<List<LoginHistoryItemDto>>.Ok(result);
    }

    public async Task<ApiResponse<List<PlatformAuditLogDto>>> GetAuditLogsAsync(int limit = 50, CancellationToken cancellationToken = default)
    {
        var safeLimit = Math.Clamp(limit, 1, 200);
        var logs = await _auditLogRepository.Query().AsNoTracking()
            .OrderByDescending(a => a.OccurredAtUtc)
            .Take(safeLimit)
            .Select(a => new PlatformAuditLogDto(
                a.Id,
                a.ActorUserId,
                a.ActorUsername,
                a.ActorRole,
                a.Action,
                a.TargetEntity,
                a.TargetId,
                a.CompanyId,
                a.ShopId,
                a.PreviousValues,
                a.UpdatedValues,
                a.OccurredAtUtc
            ))
            .ToListAsync(cancellationToken);

        return ApiResponse<List<PlatformAuditLogDto>>.Ok(logs);
    }

    public Task<ApiResponse<ApiMonitoringDto>> GetApiMetricsAsync(CancellationToken cancellationToken = default)
    {
        return Task.FromResult(ApiResponse<ApiMonitoringDto>.Ok(_telemetryTracker.GetSnapshot()));
    }

    public async Task RecordAuditAsync(
        string action,
        string targetEntity,
        string? targetId = null,
        long? companyId = null,
        long? shopId = null,
        string? previousValues = null,
        string? updatedValues = null,
        CancellationToken cancellationToken = default)
    {
        var entry = new PlatformAuditLog
        {
            ActorUserId = _currentUserService.UserId,
            ActorUsername = _currentUserService.Username ?? "System",
            ActorRole = _currentUserService.Role ?? "System",
            Action = action,
            TargetEntity = targetEntity,
            TargetId = targetId,
            CompanyId = companyId,
            ShopId = shopId,
            PreviousValues = previousValues,
            UpdatedValues = updatedValues,
            OccurredAtUtc = DateTime.UtcNow
        };

        await _auditLogRepository.AddAsync(entry, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);
    }
}
