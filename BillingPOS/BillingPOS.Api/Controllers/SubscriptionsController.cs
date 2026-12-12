using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/subscriptions")]
[Authorize]
public class SubscriptionsController : BaseApiController
{
    private readonly ISubscriptionService _subscriptionService;

    public SubscriptionsController(ISubscriptionService subscriptionService)
    {
        _subscriptionService = subscriptionService;
    }

    // Tenant Endpoints (scoped strictly to authenticated TenantId)
    [HttpGet("current")]
    [Authorize(Roles = $"{RoleConstants.Admin},{RoleConstants.Cashier}")]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetMySubscription(CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.GetMySubscriptionAsync(cancellationToken);
        if (!res.Success)
        {
            return NotFound(res);
        }
        return Ok(res);
    }

    [HttpGet("invoices")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<List<SubscriptionInvoiceDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetMyInvoices(CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.GetMySubscriptionInvoicesAsync(cancellationToken);
        return Ok(res);
    }

    [HttpPost("select-plan")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> SelectPlan([FromBody] SelectTenantPlanDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.SelectPlanAsTenantAsync(dto, cancellationToken);
        if (!res.Success)
        {
            return BadRequest(res);
        }
        return Ok(res);
    }

    // Platform SAdmin Management Endpoints
    [HttpGet("admin/tenants")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<List<TenantSubscriptionDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAllTenantSubscriptions(
        [FromQuery] TenantStatus? status = null,
        [FromQuery] string? search = null,
        CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.GetAllTenantSubscriptionsAsync(status, search, cancellationToken);
        return Ok(res);
    }

    [HttpGet("admin/tenants/{companyId:long}")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetTenantSubscription(long companyId, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.GetTenantSubscriptionByCompanyIdAsync(companyId, cancellationToken);
        if (!res.Success)
        {
            return NotFound(res);
        }
        return Ok(res);
    }

    [HttpGet("admin/tenants/{companyId:long}/invoices")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<List<SubscriptionInvoiceDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetTenantInvoices(long companyId, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.GetTenantSubscriptionInvoicesAsync(companyId, cancellationToken);
        return Ok(res);
    }

    [HttpPost("admin/tenants/{companyId:long}/assign-plan")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> AssignPlan(long companyId, [FromBody] AssignTenantPlanDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.AssignPlanBySAdminAsync(companyId, dto, cancellationToken);
        if (!res.Success)
        {
            return BadRequest(res);
        }
        return Ok(res);
    }

    [HttpPost("admin/tenants/{companyId:long}/extend-trial")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> ExtendTrial(long companyId, [FromBody] ExtendTrialDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.ExtendTrialAsync(companyId, dto, cancellationToken);
        if (!res.Success)
        {
            return BadRequest(res);
        }
        return Ok(res);
    }

    [HttpPatch("admin/tenants/{companyId:long}/status")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> UpdateStatus(long companyId, [FromBody] UpdateTenantSubscriptionStatusDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.UpdateSubscriptionStatusAsync(companyId, dto, cancellationToken);
        if (!res.Success)
        {
            return BadRequest(res);
        }
        return Ok(res);
    }

    [HttpPost("admin/run-lifecycle")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<LifecycleSweepResultDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> RunLifecycleSweep(CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.ProcessLifecycleAndRemindersAsync(cancellationToken);
        return Ok(ApiResponse<LifecycleSweepResultDto>.Ok(res, "Subscription lifecycle sweep completed."));
    }
}
