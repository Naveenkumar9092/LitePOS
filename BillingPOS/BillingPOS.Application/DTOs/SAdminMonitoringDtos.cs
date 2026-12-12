namespace BillingPOS.Application.DTOs;

public record ApplicationMonitoringItemDto(
    long AppId,
    string AppName,
    string AppCode,
    bool IsActive,
    string Version,
    int CompanyCount
);

public record CompanyOperationalSummaryDto(
    long CompanyId,
    string CompanyName,
    bool IsActive,
    int TotalBranches,
    int ActiveBranches,
    int InactiveBranches
);

public record CompanyBranchMonitoringDto(
    int TotalCompanies,
    int ActiveCompanies,
    int InactiveCompanies,
    int TotalBranches,
    int ActiveBranches,
    int InactiveBranches,
    List<CompanyOperationalSummaryDto> Companies
);

public record SyncMonitoringDto(
    int TotalDevices,
    int OnlineDevices,
    int OfflineDevices,
    int PendingSyncCount,
    int FailedSyncCount,
    DateTime? LastSuccessfulSyncUtc,
    List<DeviceStatusDto> Devices,
    List<SyncAuditLogDto> RecentSyncLogs
);

public record LoginHistoryItemDto(
    long Id,
    long? UserId,
    string Username,
    string UserRole,
    long? CompanyId,
    long? BranchId,
    DateTime LoginAtUtc,
    DateTime? LogoutOrExpiryAtUtc,
    string? IpAddress,
    string? DeviceId,
    string? UserAgent,
    bool IsSuccess,
    string? FailureReason,
    string SessionStatus
);

public record PlatformAuditLogDto(
    long Id,
    long? ActorUserId,
    string ActorUsername,
    string ActorRole,
    string Action,
    string TargetEntity,
    string? TargetId,
    long? CompanyId,
    long? BranchId,
    string? PreviousValues,
    string? UpdatedValues,
    DateTime OccurredAtUtc
);

public record EndpointMetricDto(
    string Method,
    string Path,
    long RequestCount,
    long FailedCount,
    double AvgResponseMs,
    int LastStatusCode,
    DateTime LastCalledAtUtc
);

public record HttpErrorDetailDto(
    string Method,
    string Path,
    int StatusCode,
    double ResponseMs,
    DateTime OccurredAtUtc
);

public record ApiMonitoringDto(
    long TotalRequests,
    long FailedRequests,
    double AverageResponseMs,
    List<EndpointMetricDto> Endpoints,
    List<HttpErrorDetailDto> RecentErrors
);

public record SystemMonitoringDto(
    bool DatabaseConnected,
    string DatabaseProvider,
    string Environment,
    string Version,
    string Uptime,
    DateTime ServerTimeUtc,
    DateTime? LastBackupUtc,
    string BackgroundJobStatus,
    List<string> Alerts
);

public record SAdminPlatformMonitoringOverviewDto(
    List<ApplicationMonitoringItemDto> Applications,
    CompanyBranchMonitoringDto CompanyBranch,
    SyncMonitoringDto Synchronization,
    ApiMonitoringDto ApiHealth,
    SystemMonitoringDto SystemHealth
);
