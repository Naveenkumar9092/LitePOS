using System.Net;
using System.Net.Http.Headers;
using BillingPOS.Application.Interfaces;
using BillingPOS.Application.Services;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using FluentAssertions;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.DependencyInjection;

namespace BillingPOS.Tests.IntegrationTests;

public class SAdminMonitoringTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public SAdminMonitoringTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    private string GenerateJwtForRole(string role)
    {
        using var scope = _factory.Services.CreateScope();
        var jwtService = scope.ServiceProvider.GetRequiredService<IJwtTokenService>();
        var user = new User
        {
            Id = 1,
            AppId = 1,
            CompanyId = 1,
            ShopId = 1,
            Username = role.ToLowerInvariant(),
            FullName = role,
            RoleId = role == RoleConstants.SAdmin ? 1 : (role == RoleConstants.Admin ? 2 : 3)
        };
        var (token, _) = jwtService.GenerateAccessToken(user, role, Array.Empty<string>());
        return token;
    }

    [Fact]
    public async Task NonSAdminRoles_AreBlockedFromMonitoringEndpoints()
    {
        var client = _factory.CreateClient();

        // Admin -> 403 Forbidden
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", GenerateJwtForRole(RoleConstants.Admin));
        (await client.GetAsync("/api/v1/sadmin/monitoring/overview")).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.GetAsync("/api/v1/sadmin/monitoring/login-history")).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.GetAsync("/api/v1/sadmin/monitoring/audit-logs")).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.GetAsync("/api/v1/sadmin/monitoring/api-metrics")).StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // Cashier -> 403 Forbidden
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", GenerateJwtForRole(RoleConstants.Cashier));
        (await client.GetAsync("/api/v1/sadmin/monitoring/overview")).StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task SAdmin_CanAccessAllReadOnlyMonitoringEndpoints()
    {
        var client = _factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", GenerateJwtForRole(RoleConstants.SAdmin));

        (await client.GetAsync("/api/v1/sadmin/monitoring/overview")).StatusCode.Should().Be(HttpStatusCode.OK);
        (await client.GetAsync("/api/v1/sadmin/monitoring/login-history")).StatusCode.Should().Be(HttpStatusCode.OK);
        (await client.GetAsync("/api/v1/sadmin/monitoring/audit-logs")).StatusCode.Should().Be(HttpStatusCode.OK);
        (await client.GetAsync("/api/v1/sadmin/monitoring/api-metrics")).StatusCode.Should().Be(HttpStatusCode.OK);
    }

    [Fact]
    public void ApiTelemetryTracker_RecordsRequestsAndFailuresAccurately()
    {
        var tracker = new ApiTelemetryTracker();
        tracker.RecordRequest("GET", "/api/v1/health", 200, 12);
        tracker.RecordRequest("POST", "/api/v1/billing/create", 403, 5);

        var snapshot = tracker.GetSnapshot();
        snapshot.TotalRequests.Should().Be(2);
        snapshot.FailedRequests.Should().Be(1);
        snapshot.AverageResponseMs.Should().Be(8.5);
        snapshot.Endpoints.Should().HaveCount(2);
        snapshot.RecentErrors.Should().ContainSingle(e => e.StatusCode == 403 && e.Path == "/api/v1/billing/create");
    }
}
