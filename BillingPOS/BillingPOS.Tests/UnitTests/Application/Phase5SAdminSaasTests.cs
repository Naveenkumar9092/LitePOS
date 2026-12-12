using BillingPOS.Application.DTOs;
using BillingPOS.Application.Services;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using BillingPOS.Infrastructure.Repositories;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Moq;

namespace BillingPOS.Tests.UnitTests.Application;

public class Phase5SAdminSaasTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly DateTime _utcNow = new(2026, 12, 12, 10, 0, 0, DateTimeKind.Utc);

    public Phase5SAdminSaasTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_Phase5Saas_{Guid.NewGuid()}")
            .Options;
        _dbContext = new BillingPOSDbContext(options);
        SeedData();
    }

    private void SeedData()
    {
        _dbContext.Companies.AddRange(
            new Company { Id = 1, AppId = 1, TenantCode = "T1", CompanyName = "Cafe One", Email = "c1@t.com", MobileNumber = "9000000001", IsActive = true, TenantStatus = TenantStatus.Active },
            new Company { Id = 2, AppId = 1, TenantCode = "T2", CompanyName = "Gelato Two", Email = "c2@t.com", MobileNumber = "9000000002", IsActive = true, TenantStatus = TenantStatus.TrialActive },
            new Company { Id = 3, AppId = 1, TenantCode = "T3", CompanyName = "Food Court Three", Email = "c3@t.com", MobileNumber = "9000000003", IsActive = false, TenantStatus = TenantStatus.Suspended }
        );
        var planMonthly = new SubscriptionPlan
        {
            Id = 1,
            PlanCode = "M1",
            PlanName = "Monthly 1000",
            PlanType = SubscriptionPlanType.Monthly,
            MonthlyPrice = 1000m,
            YearlyPrice = 10000m,
            IsActive = true
        };
        _dbContext.SubscriptionPlans.Add(planMonthly);
        _dbContext.TenantSubscriptions.AddRange(
            new TenantSubscription { Id = 1, CompanyId = 1, PlanId = 1, Status = TenantStatus.Active, BillingCycle = SubscriptionBillingCycle.Monthly, StartsAtUtc = _utcNow, CurrentPeriodStartUtc = _utcNow, CurrentPeriodEndUtc = _utcNow.AddDays(5), IsActive = true },
            new TenantSubscription { Id = 2, CompanyId = 2, PlanId = 1, Status = TenantStatus.TrialActive, BillingCycle = SubscriptionBillingCycle.Trial, StartsAtUtc = _utcNow, TrialEndsAtUtc = _utcNow.AddDays(3), CurrentPeriodStartUtc = _utcNow, CurrentPeriodEndUtc = _utcNow.AddDays(3), IsActive = true }
        );
        _dbContext.SaaSPaymentTransactions.Add(new SaaSPaymentTransaction
        {
            Id = 1,
            CompanyId = 1,
            PlanId = 1,
            SubscriptionId = 1,
            GatewayOrderId = "ord_1",
            IdempotencyKey = "idem_1",
            Amount = 1000m,
            Status = SaasPaymentStatus.Succeeded,
            IsActive = true
        });
        // Add a POS customer Payment (50,000) to prove SaaS Overview revenue does NOT mix tenant POS sales
        _dbContext.Invoices.Add(new Invoice { Id = 1, CompanyId = 1, ShopId = 1, CashierId = 1, InvoiceNumber = "INV-1", InvoiceGuid = Guid.NewGuid(), GrandTotal = 50000m });
        _dbContext.Payments.Add(new Payment { Id = 1, InvoiceId = 1, PaymentGuid = Guid.NewGuid(), Amount = 50000m, PaymentStatus = PaymentStatus.Paid });
        _dbContext.SaveChanges();
    }

    private ICurrentUserService MockUser(long userId, long companyId, string role)
    {
        var mock = new Mock<ICurrentUserService>();
        mock.SetupGet(x => x.IsAuthenticated).Returns(true);
        mock.SetupGet(x => x.UserId).Returns(userId);
        mock.SetupGet(x => x.CompanyId).Returns(companyId);
        mock.SetupGet(x => x.TenantId).Returns(companyId > 0 ? companyId : (long?)null);
        mock.SetupGet(x => x.Role).Returns(role);
        mock.SetupGet(x => x.IsSAdmin).Returns(role == RoleConstants.SAdmin);
        return mock.Object;
    }

    private SAdminSaasService CreateService(long userId, long companyId, string role)
    {
        var clock = new Mock<IDateTimeService>();
        clock.SetupGet(x => x.UtcNow).Returns(_utcNow);
        return new SAdminSaasService(
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SaaSPaymentTransaction>(_dbContext),
            new GenericRepository<SupportAccessGrant>(_dbContext),
            MockUser(userId, companyId, role),
            clock.Object,
            new UnitOfWork(_dbContext));
    }

    [Fact]
    public async Task SaasOverview_ComputesMrrArrAndIsolatesSaasRevenueFromPosSales()
    {
        var svc = CreateService(1, 0, RoleConstants.SAdmin);
        var res = await svc.GetSaasOverviewAsync();

        res.Success.Should().BeTrue();
        res.Data!.TotalTenants.Should().Be(3);
        res.Data.ActiveTenants.Should().Be(1);
        res.Data.TrialTenants.Should().Be(1);
        res.Data.SuspendedTenants.Should().Be(1);
        res.Data.TotalSubscriptionRevenue.Should().Be(1000m); // Must NOT include the 50,000 POS payment
        res.Data.MonthlyRecurringRevenue.Should().Be(1000m);
        res.Data.AnnualRecurringRevenue.Should().Be(12000m);
        res.Data.UpcomingRenewalsCount.Should().Be(2);
    }

    [Fact]
    public async Task SupportAccessGrant_RequiresTenantConsent_AndCanBeRevoked()
    {
        var tenant1Svc = CreateService(10, 1, RoleConstants.Admin);
        var tenant2Svc = CreateService(20, 2, RoleConstants.Admin);

        var grantRes = await tenant1Svc.GrantSupportAccessAsync(new GrantSupportAccessDto("Printer diagnostic help", 60));
        grantRes.Success.Should().BeTrue();
        grantRes.Data!.IsActive.Should().BeTrue();

        // Cross-tenant admin cannot revoke Tenant 1's grant
        var crossRevoke = await tenant2Svc.RevokeSupportAccessAsync(grantRes.Data.Id);
        crossRevoke.Success.Should().BeFalse();

        // Tenant 1 admin revokes cleanly
        var revoke = await tenant1Svc.RevokeSupportAccessAsync(grantRes.Data.Id);
        revoke.Success.Should().BeTrue();
        revoke.Data!.IsActive.Should().BeFalse();
    }

    public void Dispose() => _dbContext.Dispose();
}
