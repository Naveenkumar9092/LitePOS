using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using FluentAssertions;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.IdentityModel.Tokens;

namespace BillingPOS.Tests.IntegrationTests;

public class TenantIsolationMiddlewareTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public TenantIsolationMiddlewareTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    private string GenerateJwtForRole(long userId, string username, string role, long companyId, long? shopId)
    {
        using var scope = _factory.Services.CreateScope();
        var jwtService = scope.ServiceProvider.GetRequiredService<IJwtTokenService>();
        var user = new User
        {
            Id = userId,
            AppId = 1,
            CompanyId = companyId,
            ShopId = shopId,
            Username = username,
            FullName = username,
            RoleId = role == RoleConstants.SAdmin ? 1 : (role == RoleConstants.Admin ? 2 : 3)
        };
        var (token, _) = jwtService.GenerateAccessToken(user, role, Array.Empty<string>());
        return token;
    }

    [Fact]
    public async Task NonSAdmin_WithMissingTenantIdClaim_IsRejectedWith403()
    {
        using var scope = _factory.Services.CreateScope();
        var config = scope.ServiceProvider.GetRequiredService<IConfiguration>();
        var secret = Environment.GetEnvironmentVariable("JWT_SECRET")
            ?? config["JwtSettings:Secret"]
            ?? "SuperSecretKeyForLitePOSBillingAppProductionGrade1234567890!";
        var issuer = config["JwtSettings:Issuer"] ?? "LitePOS.Api";
        var audience = config["JwtSettings:Audience"] ?? "LitePOS.Client";
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(secret));

        // Craft an Admin JWT missing both tenantId and companyId claims
        var token = new JwtSecurityToken(
            issuer: issuer,
            audience: audience,
            claims: new[]
            {
                new Claim(JwtRegisteredClaimNames.Sub, "99"),
                new Claim(ClaimTypes.NameIdentifier, "99"),
                new Claim(ClaimTypes.Name, "rogue_admin"),
                new Claim(ClaimTypes.Role, RoleConstants.Admin),
                new Claim("appId", "1")
            },
            expires: DateTime.UtcNow.AddMinutes(15),
            signingCredentials: new SigningCredentials(key, SecurityAlgorithms.HmacSha256));

        var rawJwt = new JwtSecurityTokenHandler().WriteToken(token);
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", rawJwt);

        var resp = await client.GetAsync("/api/v1/customers");
        resp.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task SuspendedTenant_IsBlockedImmediatelyWith403()
    {
        long suspendedCompanyId;
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<BillingPOSDbContext>();
            var cache = scope.ServiceProvider.GetRequiredService<IMemoryCache>();

            var uniqueTag = Guid.NewGuid().ToString("N")[..10];
            var suspendedCo = new Company
            {
                AppId = 1,
                TenantCode = $"SUSP-{uniqueTag}",
                CompanyName = "Suspended Tenant Store",
                Email = $"suspended-{uniqueTag}@test.com",
                MobileNumber = "9000000099",
                IsActive = false,
                TenantStatus = TenantStatus.Suspended
            };
            db.Companies.Add(suspendedCo);
            await db.SaveChangesAsync();
            suspendedCompanyId = suspendedCo.Id;
            cache.Remove($"tenant_status_{suspendedCompanyId}");
        }

        var token = GenerateJwtForRole(999, "suspended_admin", RoleConstants.Admin, suspendedCompanyId, shopId: 1);
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);

        var resp = await client.GetAsync("/api/v1/customers");
        resp.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task Admin_CannotCreateBranch_SingleShopPerTenant()
    {
        var token = GenerateJwtForRole(2, "admin", RoleConstants.Admin, companyId: 1, shopId: 1);
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);

        var resp = await client.PostAsJsonAsync("/api/v1/branches", new CreateBranchDto(
            ShopName: "Second Branch Attempt",
            AddressLine1: "Addr",
            AddressLine2: null,
            City: "Chennai",
            State: "TN",
            Pincode: "600001",
            Country: "India",
            ContactNumber: "9999999999",
            Email: "second@test.com",
            TimeZone: null,
            CurrencyCode: null,
            InvoiceHeader: null,
            InvoiceFooter: null));

        resp.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }
}
