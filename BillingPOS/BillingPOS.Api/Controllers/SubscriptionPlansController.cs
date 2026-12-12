using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/subscription-plans")]
public class SubscriptionPlansController : BaseApiController
{
    private readonly ISubscriptionService _subscriptionService;

    public SubscriptionPlansController(ISubscriptionService subscriptionService)
    {
        _subscriptionService = subscriptionService;
    }

    [HttpGet]
    [AllowAnonymous]
    [ProducesResponseType(typeof(ApiResponse<List<SubscriptionPlanDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetPlans([FromQuery] bool activeOnly = true, CancellationToken cancellationToken = default)
    {
        var plans = await _subscriptionService.GetPlansAsync(activeOnly, cancellationToken);
        return Ok(ApiResponse<List<SubscriptionPlanDto>>.Ok(plans));
    }

    [HttpGet("{id:long}")]
    [AllowAnonymous]
    [ProducesResponseType(typeof(ApiResponse<SubscriptionPlanDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetPlanById(long id, CancellationToken cancellationToken = default)
    {
        var plan = await _subscriptionService.GetPlanByIdAsync(id, cancellationToken);
        if (plan == null)
        {
            return NotFound(ApiResponse.Fail("Subscription plan not found."));
        }
        return Ok(ApiResponse<SubscriptionPlanDto>.Ok(plan));
    }

    [HttpPost]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<SubscriptionPlanDto>), StatusCodes.Status201Created)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> CreatePlan([FromBody] CreateSubscriptionPlanDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.CreatePlanAsync(dto, cancellationToken);
        if (!res.Success)
        {
            return BadRequest(res);
        }
        return CreatedAtAction(nameof(GetPlanById), new { id = res.Data!.Id }, res);
    }

    [HttpPut("{id:long}")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<SubscriptionPlanDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> UpdatePlan(long id, [FromBody] UpdateSubscriptionPlanDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _subscriptionService.UpdatePlanAsync(id, dto, cancellationToken);
        if (!res.Success)
        {
            return BadRequest(res);
        }
        return Ok(res);
    }
}
