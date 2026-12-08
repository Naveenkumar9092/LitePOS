using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

/// <summary>
/// Strictly READ-ONLY platform monitoring endpoints exclusively for SAdmin.
/// </summary>
[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/sadmin/monitoring")]
[Authorize(Roles = RoleConstants.SAdmin)]
public class SAdminMonitoringController : BaseApiController
{
    private readonly ISAdminMonitoringService _monitoringService;

    public SAdminMonitoringController(ISAdminMonitoringService monitoringService)
    {
        _monitoringService = monitoringService;
    }

    [HttpGet("overview")]
    [ProducesResponseType(typeof(ApiResponse<SAdminPlatformMonitoringOverviewDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetOverview(CancellationToken cancellationToken)
    {
        var result = await _monitoringService.GetOverviewAsync(cancellationToken);
        return Ok(result);
    }

    [HttpGet("login-history")]
    [ProducesResponseType(typeof(ApiResponse<List<LoginHistoryItemDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetLoginHistory([FromQuery] int limit = 50, CancellationToken cancellationToken = default)
    {
        var result = await _monitoringService.GetLoginHistoryAsync(limit, cancellationToken);
        return Ok(result);
    }

    [HttpGet("audit-logs")]
    [ProducesResponseType(typeof(ApiResponse<List<PlatformAuditLogDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAuditLogs([FromQuery] int limit = 50, CancellationToken cancellationToken = default)
    {
        var result = await _monitoringService.GetAuditLogsAsync(limit, cancellationToken);
        return Ok(result);
    }

    [HttpGet("api-metrics")]
    [ProducesResponseType(typeof(ApiResponse<ApiMonitoringDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetApiMetrics(CancellationToken cancellationToken)
    {
        var result = await _monitoringService.GetApiMetricsAsync(cancellationToken);
        return Ok(result);
    }
}
