using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/public")]
[AllowAnonymous]
public class PublicController : BaseApiController
{
    private readonly ITenantOnboardingService _onboardingService;
    private readonly ISubscriptionService _subscriptionService;

    public PublicController(
        ITenantOnboardingService onboardingService,
        ISubscriptionService subscriptionService)
    {
        _onboardingService = onboardingService;
        _subscriptionService = subscriptionService;
    }

    [HttpGet("plans")]
    [ProducesResponseType(typeof(ApiResponse<List<SubscriptionPlanDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetPublicPlans(CancellationToken cancellationToken = default)
    {
        var plans = await _subscriptionService.GetPlansAsync(activeOnly: true, cancellationToken);
        return Ok(ApiResponse<List<SubscriptionPlanDto>>.Ok(plans));
    }

    [HttpPost("send-otp")]
    [ProducesResponseType(typeof(ApiResponse<SendRegistrationOtpResultDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> SendOtp([FromBody] SendRegistrationOtpDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _onboardingService.SendRegistrationOtpAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpPost("register")]
    [ProducesResponseType(typeof(ApiResponse<PublicRegisterResponseDto>), StatusCodes.Status201Created)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> Register([FromBody] PublicRegisterTenantDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _onboardingService.RegisterTenantAsync(dto, cancellationToken);
        return res.Success ? Created("/api/v1/company/profile", res) : BadRequest(res);
    }

    [HttpPost("contact")]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status200OK)]
    public async Task<IActionResult> Contact([FromBody] PublicContactInquiryDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _onboardingService.SubmitContactInquiryAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }
}
