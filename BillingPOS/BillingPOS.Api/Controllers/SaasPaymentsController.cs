using System.Text;
using Asp.Versioning;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Enums;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/saas-payments")]
public class SaasPaymentsController : BaseApiController
{
    private readonly ISaasPaymentService _saasPaymentService;

    public SaasPaymentsController(ISaasPaymentService saasPaymentService)
    {
        _saasPaymentService = saasPaymentService;
    }

    [HttpPost("checkout")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<SaasCheckoutSessionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> InitiateCheckout([FromBody] InitiateSaasCheckoutDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _saasPaymentService.InitiateCheckoutAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpPost("verify")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<TenantSubscriptionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> VerifyPayment([FromBody] VerifySaasPaymentDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _saasPaymentService.VerifyAndActivateAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpPost("failure")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<SaasPaymentTransactionDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> RecordFailure([FromBody] RecordSaasPaymentFailureDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _saasPaymentService.RecordFailureAsync(dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpGet("history")]
    [Authorize(Roles = RoleConstants.Admin)]
    [ProducesResponseType(typeof(ApiResponse<List<SaasPaymentTransactionDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetMyHistory(CancellationToken cancellationToken = default)
    {
        var res = await _saasPaymentService.GetMyPaymentHistoryAsync(cancellationToken);
        return Ok(res);
    }

    [HttpPost("webhook/{provider}")]
    [AllowAnonymous]
    [ProducesResponseType(typeof(ApiResponse<SaasWebhookProcessResultDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> ReceiveWebhook(string provider, CancellationToken cancellationToken = default)
    {
        if (!Enum.TryParse<SaasGatewayProvider>(provider, ignoreCase: true, out var parsedProvider))
        {
            return BadRequest(ApiResponse.Fail($"Unknown payment gateway provider '{provider}'."));
        }

        using var reader = new StreamReader(Request.Body, Encoding.UTF8);
        var rawPayload = await reader.ReadToEndAsync(cancellationToken);
        var signatureHeader = Request.Headers["X-Razorpay-Signature"].FirstOrDefault()
            ?? Request.Headers["X-Saas-Signature"].FirstOrDefault()
            ?? string.Empty;

        var res = await _saasPaymentService.ProcessWebhookAsync(parsedProvider, rawPayload, signatureHeader, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }

    [HttpGet("admin/transactions")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<List<SaasPaymentTransactionDto>>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAllTransactions(
        [FromQuery] long? companyId = null,
        [FromQuery] SaasPaymentStatus? status = null,
        CancellationToken cancellationToken = default)
    {
        var res = await _saasPaymentService.GetAllTransactionsAsync(companyId, status, cancellationToken);
        return Ok(res);
    }

    [HttpPost("admin/transactions/{id:long}/refund")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    [ProducesResponseType(typeof(ApiResponse<SaasPaymentTransactionDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiResponse), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> RefundTransaction(long id, [FromBody] RefundSaasPaymentDto dto, CancellationToken cancellationToken = default)
    {
        var res = await _saasPaymentService.RefundTransactionAsync(id, dto, cancellationToken);
        return res.Success ? Ok(res) : BadRequest(res);
    }
}
