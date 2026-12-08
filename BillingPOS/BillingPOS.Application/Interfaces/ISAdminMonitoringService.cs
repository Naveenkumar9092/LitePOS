using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface ISAdminMonitoringService
{
    Task<ApiResponse<SAdminPlatformMonitoringOverviewDto>> GetOverviewAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<List<LoginHistoryItemDto>>> GetLoginHistoryAsync(int limit = 50, CancellationToken cancellationToken = default);
    Task<ApiResponse<List<PlatformAuditLogDto>>> GetAuditLogsAsync(int limit = 50, CancellationToken cancellationToken = default);
    Task<ApiResponse<ApiMonitoringDto>> GetApiMetricsAsync(CancellationToken cancellationToken = default);

    Task RecordAuditAsync(
        string action,
        string targetEntity,
        string? targetId = null,
        long? companyId = null,
        long? shopId = null,
        string? previousValues = null,
        string? updatedValues = null,
        CancellationToken cancellationToken = default);
}
