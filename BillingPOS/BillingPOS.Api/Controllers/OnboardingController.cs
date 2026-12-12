using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/onboarding")]
[Authorize(Roles = RoleConstants.Admin)]
public class OnboardingController : BaseApiController
{
    private readonly ITenantOnboardingService _onboardingService;

    public OnboardingController(ITenantOnboardingService onboardingService)
    {
        _onboardingService = onboardingService;
    }

    [HttpGet("checklist")]
    [ProducesResponseType(typeof(ApiResponse<OnboardingChecklistDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetChecklist(CancellationToken cancellationToken = default)
    {
        var res = await _onboardingService.GetOnboardingChecklistAsync(cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }
}
