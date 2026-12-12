using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace BillingPOS.Api.Controllers;

[Authorize]
public class CompanyController : BaseApiController
{
    private readonly ICompanyService _companyService;

    public CompanyController(ICompanyService companyService)
    {
        _companyService = companyService;
    }

    [HttpPost("setup")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    public async Task<IActionResult> SetupCompany([FromBody] CompanySetupRequestDto request, CancellationToken cancellationToken)
    {
        var result = await _companyService.SetupCompanyAsync(request, cancellationToken);
        return CreatedResponse("/api/v1/company/profile", result, "Company and Shop registered successfully.");
    }

    [HttpGet("all")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    public async Task<IActionResult> GetAllCompanies(CancellationToken cancellationToken)
    {
        var result = await _companyService.GetAllCompaniesAsync(cancellationToken);
        return OkResponse(result, "Companies retrieved successfully.");
    }

    [HttpPatch("{id:long}/status")]
    [Authorize(Roles = RoleConstants.SAdmin)]
    public async Task<IActionResult> UpdateCompanyStatus(long id, [FromBody] UpdateApplicationStatusDto request, CancellationToken cancellationToken)
    {
        var result = await _companyService.UpdateCompanyStatusAsync(id, request.IsActive, cancellationToken);
        return OkResponse(result, $"Company {(request.IsActive ? "activated" : "deactivated")} successfully.");
    }

    [HttpGet("profile")]
    public async Task<IActionResult> GetProfile(CancellationToken cancellationToken)
    {
        var result = await _companyService.GetCompanyProfileAsync(cancellationToken);
        return OkResponse(result, "Company profile retrieved successfully.");
    }

    [HttpGet("export")]
    [Authorize(Roles = RoleConstants.Admin)]
    public async Task<IActionResult> ExportTenantData(CancellationToken cancellationToken)
    {
        var result = await _companyService.ExportTenantDataAsync(cancellationToken);
        return OkResponse(result, "Tenant compliance export generated.");
    }

    [HttpPut("profile")]
    [Authorize(Roles = $"{RoleConstants.SAdmin},{RoleConstants.Admin}")]
    public async Task<IActionResult> UpdateProfile([FromBody] UpdateCompanyProfileDto request, CancellationToken cancellationToken)
    {
        var result = await _companyService.UpdateCompanyProfileAsync(request, cancellationToken);
        return OkResponse(result, "Company profile updated successfully.");
    }

    [HttpGet("configuration")]
    public async Task<IActionResult> GetConfiguration(CancellationToken cancellationToken)
    {
        var result = await _companyService.GetShopConfigurationAsync(cancellationToken);
        return OkResponse(result, "Shop configuration retrieved successfully.");
    }

    [HttpPut("configuration")]
    [Authorize(Roles = $"{RoleConstants.SAdmin},{RoleConstants.Admin}")]
    public async Task<IActionResult> UpdateConfiguration([FromBody] UpdateShopConfigurationDto request, CancellationToken cancellationToken)
    {
        var result = await _companyService.UpdateShopConfigurationAsync(request, cancellationToken);
        return OkResponse(result, "Shop configuration updated successfully.");
    }

    [HttpPost("logo")]
    [Authorize(Roles = $"{RoleConstants.SAdmin},{RoleConstants.Admin}")]
    public async Task<IActionResult> UploadLogo(IFormFile file, CancellationToken cancellationToken)
    {
        if (file == null || file.Length == 0)
        {
            return BadRequestResponse("Please provide an image file.");
        }

        if (file.Length > 5 * 1024 * 1024)
        {
            return BadRequestResponse("File size cannot exceed 5MB.");
        }

        using var stream = file.OpenReadStream();
        var storageKey = await _companyService.UploadLogoAsync(stream, file.FileName, file.ContentType, cancellationToken);
        var fileUrl = storageKey.StartsWith("http") ? storageKey : $"/uploads/company/{storageKey}";

        return OkResponse(new { LogoStorageKey = storageKey, FileUrl = fileUrl }, "Logo uploaded successfully.");
    }
}

