using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/sadmin/saas")]
[Authorize(Roles = RoleConstants.SAdmin)]
public class SAdminSaasController : BaseApiController
{
    private readonly ISAdminSaasService _sadminSaasService;
    private readonly IPlatformConfigService _platformConfigService;

    public SAdminSaasController(
        ISAdminSaasService sadminSaasService,
        IPlatformConfigService platformConfigService)
    {
        _sadminSaasService = sadminSaasService;
        _platformConfigService = platformConfigService;
    }

    [HttpGet("overview")]
    [ProducesResponseType(typeof(ApiResponse<SAdminSaasOverviewDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetOverview(CancellationToken cancellationToken = default)
    {
        var res = await _sadminSaasService.GetSaasOverviewAsync(cancellationToken);
        return Ok(res);
    }

    [HttpDelete("tenants/{companyId:long}")]
    [ProducesResponseType(typeof(ApiResponse<TenantRetentionResultDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> ArchiveTenant(long companyId, [FromQuery] string reason = "Tenant retention offboarding", CancellationToken cancellationToken = default)
    {
        var res = await _sadminSaasService.ArchiveTenantWithRetentionAsync(companyId, reason, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpGet("communication-config")]
    [ProducesResponseType(typeof(ApiResponse<PlatformCommunicationConfigDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetCommunicationConfig(CancellationToken cancellationToken = default)
    {
        var res = await _platformConfigService.GetCommunicationConfigAsync(cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpPut("communication-config")]
    [ProducesResponseType(typeof(ApiResponse<PlatformCommunicationConfigDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> UpdateCommunicationConfig([FromBody] UpdatePlatformCommunicationConfigDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _platformConfigService.UpdateCommunicationConfigAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpPost("communication-config/test")]
    [ProducesResponseType(typeof(ApiResponse<TestPlatformCommunicationResultDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> TestCommunicationConfig([FromBody] TestPlatformCommunicationDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _platformConfigService.SendTestCommunicationAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }
}

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/support-access")]
[Authorize]
public class SupportAccessController : BaseApiController
{
    private readonly ISAdminSaasService _sadminSaasService;

    public SupportAccessController(ISAdminSaasService sadminSaasService)
    {
        _sadminSaasService = sadminSaasService;
    }

    [HttpGet]
    [Authorize(Roles = $"{RoleConstants.SAdmin},{RoleConstants.Admin}")]
    [ProducesResponseType(typeof(ApiResponse<List<SupportAccessGrantDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetGrants(CancellationToken cancellationToken = default)
    {
        var res = await _sadminSaasService.GetSupportAccessGrantsAsync(cancellationToken);
        return Ok(res);
    }

    [HttpPost("grant")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<SupportAccessGrantDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> Grant([FromBody] GrantSupportAccessDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _sadminSaasService.GrantSupportAccessAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpPost("{id:long}/revoke")]
    [Authorize(Roles = $"{RoleConstants.SAdmin},{RoleConstants.Admin}")]
    [ProducesResponseType(typeof(ApiResponse<SupportAccessGrantDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> Revoke(long id, CancellationToken cancellationToken = default)
    {
        var res = await _sadminSaasService.RevokeSupportAccessAsync(id, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }
}
