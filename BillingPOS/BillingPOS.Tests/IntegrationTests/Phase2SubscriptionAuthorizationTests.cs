using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using FluentAssertions;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;

namespace BillingPOS.Tests.IntegrationTests;

public class Phase2SubscriptionAuthorizationTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public Phase2SubscriptionAuthorizationTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    private string GenerateJwt(long userId, string username, string role, long? companyId, long? shopId)
    {
        using var scope = _factory.Services.CreateScope();
        var jwtService = scope.ServiceProvider.GetRequiredService<IJwtTokenService>();
        var user = new User
        {
            Id = userId,
            AppId = companyId.HasValue ? 1 : null,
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
    public async Task OnlySAdmin_CanCreateSubscriptionPlans_AndManageTenantPlans()
    {
        var client = _factory.CreateClient();
        var adminJwt = GenerateJwt(2, "admin", RoleConstants.Admin, companyId: 1, shopId: 1);
        var sadminJwt = GenerateJwt(1, "sadmin", RoleConstants.SAdmin, companyId: null, shopId: null);

        var planDto = new CreateSubscriptionPlanDto(
            PlanCode: $"ENT_{Guid.NewGuid():N}"[..16],
            PlanName: "Enterprise Custom",
            Description: "Custom test plan",
            PlanType: SubscriptionPlanType.Custom,
            MonthlyPrice: 2999m,
            YearlyPrice: 29990m,
            TrialDurationDays: 14,
            MaxCashierUsers: 50,
            MaxProducts: 10000);

        // Tenant Admin -> 403 Forbidden
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", adminJwt);
        (await client.PostAsJsonAsync("/api/v1/subscription-plans", planDto)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.PostAsync("/api/v1/subscriptions/admin/run-lifecycle", null)).StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // SAdmin -> 201 Created
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sadminJwt);
        var createResp = await client.PostAsJsonAsync("/api/v1/subscription-plans", planDto);
        createResp.StatusCode.Should().Be(HttpStatusCode.Created);
    }

    [Fact]
    public async Task ExpiredTenantPastGracePeriod_AllowsReadOnlyAndRenewal_BlocksPosWrites()
    {
        long expiredCompanyId;
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<BillingPOSDbContext>();
            var cache = scope.ServiceProvider.GetRequiredService<IMemoryCache>();

            var plan = db.SubscriptionPlans.First();
            var company = new Company
            {
                AppId = 1,
                TenantCode = $"EXP-{Guid.NewGuid():N}"[..16],
                CompanyName = "Expired Gelato Shop",
                Email = $"exp-{Guid.NewGuid():N}@test.com",
                MobileNumber = "9000000088",
                IsActive = true,
                TenantStatus = TenantStatus.Expired
            };
            db.Companies.Add(company);
            await db.SaveChangesAsync();

            expiredCompanyId = company.Id;
            var past = DateTime.UtcNow.AddDays(-10);
            db.TenantSubscriptions.Add(new TenantSubscription
            {
                CompanyId = expiredCompanyId,
                PlanId = plan.Id,
                Status = TenantStatus.Expired,
                BillingCycle = SubscriptionBillingCycle.Monthly,
                StartsAtUtc = past.AddMonths(-1),
                CurrentPeriodStartUtc = past.AddMonths(-1),
                CurrentPeriodEndUtc = past,
                GraceEndsAtUtc = past.AddDays(3), // Still in the past (-7d)
                IsActive = true
            });
            await db.SaveChangesAsync();

            cache.Remove($"tenant_status_{expiredCompanyId}");
            cache.Remove($"subscription_entitlements_{expiredCompanyId}");
        }

        var client = _factory.CreateClient();
        var expiredAdminJwt = GenerateJwt(888, "expired_admin", RoleConstants.Admin, companyId: expiredCompanyId, shopId: 1);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", expiredAdminJwt);

        // Read-only export / subscription check remains allowed
        (await client.GetAsync("/api/v1/subscriptions/current")).StatusCode.Should().Be(HttpStatusCode.OK);
        (await client.GetAsync("/api/v1/customers")).StatusCode.Should().Be(HttpStatusCode.OK);

        // Mutating operational writes are blocked with 403 Forbidden
        var writeResp = await client.PostAsJsonAsync("/api/v1/customers", new CreateCustomerDto(
            CustomerName: "Walk In",
            MobileNumber: "9999999999"));
        writeResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task SAdminCommunicationSetup_IsStrictlyRestrictedToSAdmin()
    {
        var client = _factory.CreateClient();
        var adminJwt = GenerateJwt(2, "admin", RoleConstants.Admin, companyId: 1, shopId: 1);
        var cashierJwt = GenerateJwt(10, "cashier1", RoleConstants.Cashier, companyId: 1, shopId: 1);
        var sadminJwt = GenerateJwt(1, "sadmin", RoleConstants.SAdmin, companyId: null, shopId: null);

        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", adminJwt);
        (await client.GetAsync("/api/v1/sadmin/saas/communication-config")).StatusCode.Should().Be(HttpStatusCode.Forbidden);

        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", cashierJwt);
        (await client.GetAsync("/api/v1/sadmin/saas/communication-config")).StatusCode.Should().Be(HttpStatusCode.Forbidden);

        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sadminJwt);
        (await client.GetAsync("/api/v1/sadmin/saas/communication-config")).StatusCode.Should().Be(HttpStatusCode.OK);
    }
}
