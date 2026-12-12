using BillingPOS.Application.DTOs;
using BillingPOS.Application.Services;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using BillingPOS.Infrastructure.Repositories;
using FluentAssertions;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;

namespace BillingPOS.Tests.UnitTests.Application;

public class Phase2SubscriptionLifecycleTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());
    private DateTime _utcNow = new(2026, 12, 1, 10, 0, 0, DateTimeKind.Utc);

    public Phase2SubscriptionLifecycleTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_Phase2Sub_{Guid.NewGuid()}")
            .Options;

        _dbContext = new BillingPOSDbContext(options);
        SeedBaseline();
    }

    private void SeedBaseline()
    {
        _dbContext.Companies.AddRange(
            new Company { Id = 1, AppId = 1, TenantCode = "TENANT-1", CompanyName = "Alpha Cafe", Email = "a@cafe.com", MobileNumber = "9000000001", IsActive = true },
            new Company { Id = 2, AppId = 1, TenantCode = "TENANT-2", CompanyName = "Beta Gelato", Email = "b@gelato.com", MobileNumber = "9000000002", IsActive = true }
        );
        _dbContext.Shops.AddRange(
            new Shop { Id = 1, AppId = 1, CompanyId = 1, ShopName = "Alpha Main", IsActive = true, IsDefault = true },
            new Shop { Id = 2, AppId = 1, CompanyId = 2, ShopName = "Beta Main", IsActive = true, IsDefault = true }
        );
        _dbContext.Categories.Add(new Category { Id = 1, CompanyId = 1, CategoryName = "Coffee", DisplayOrder = 1, IsActive = true });
        _dbContext.Roles.Add(new Role { Id = 3, Name = RoleConstants.Cashier, Description = "Cashier", IsActive = true });
        _dbContext.SaveChanges();
    }

    private ICurrentUserService MockUser(long userId, long companyId, string role)
    {
        var mock = new Mock<ICurrentUserService>();
        mock.SetupGet(x => x.IsAuthenticated).Returns(true);
        mock.SetupGet(x => x.UserId).Returns(userId);
        mock.SetupGet(x => x.CompanyId).Returns(companyId);
        mock.SetupGet(x => x.TenantId).Returns(companyId > 0 ? companyId : (long?)null);
        mock.SetupGet(x => x.ShopId).Returns(companyId > 0 ? companyId : (long?)null);
        mock.SetupGet(x => x.Role).Returns(role);
        mock.SetupGet(x => x.IsSAdmin).Returns(string.Equals(role, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase));
        mock.SetupGet(x => x.AppId).Returns(1);
        return mock.Object;
    }

    private IDateTimeService MockClock()
    {
        var mock = new Mock<IDateTimeService>();
        mock.SetupGet(x => x.UtcNow).Returns(() => _utcNow);
        mock.SetupGet(x => x.Now).Returns(() => _utcNow.ToLocalTime());
        return mock.Object;
    }

    private SubscriptionService CreateService(ICurrentUserService user) => new(
        new GenericRepository<SubscriptionPlan>(_dbContext),
        new GenericRepository<TenantSubscription>(_dbContext),
        new GenericRepository<SubscriptionInvoice>(_dbContext),
        new GenericRepository<Company>(_dbContext),
        new GenericRepository<User>(_dbContext),
        new GenericRepository<Product>(_dbContext),
        new UnitOfWork(_dbContext),
        user,
        MockClock(),
        NullLogger<SubscriptionService>.Instance,
        monitoringService: null,
        cache: _cache);

    [Fact]
    public async Task ConfigurablePlanLimits_EnforceMaxCashiersAndMaxProducts()
    {
        var sadminSub = CreateService(MockUser(1, 0, RoleConstants.SAdmin));
        var planRes = await sadminSub.CreatePlanAsync(new CreateSubscriptionPlanDto(
            PlanCode: "MICRO_SHOP",
            PlanName: "Micro Shop",
            Description: "1 cashier, 2 products",
            PlanType: SubscriptionPlanType.Monthly,
            MonthlyPrice: 499m,
            YearlyPrice: 4990m,
            TrialDurationDays: 7,
            MaxCashierUsers: 1,
            MaxProducts: 2));
        planRes.Success.Should().BeTrue();

        var assignRes = await sadminSub.AssignPlanBySAdminAsync(1, new AssignTenantPlanDto(planRes.Data!.Id, SubscriptionBillingCycle.Monthly, IssuePaidInvoice: true));
        assignRes.Success.Should().BeTrue();
        assignRes.Data!.Status.Should().Be(TenantStatus.Active);

        // Verify isolated SaaS Invoice was created (not in POS Invoices table)
        var saasInvoices = await _dbContext.SubscriptionInvoices.Where(i => i.CompanyId == 1).ToListAsync();
        saasInvoices.Should().ContainSingle(i => i.InvoiceNumber.StartsWith("SAAS-202612-") && i.Status == SubscriptionInvoiceStatus.Paid);
        (await _dbContext.Invoices.AnyAsync()).Should().BeFalse();

        // ProductService limit test (MaxProducts = 2)
        var validCreateProd = new Mock<IValidator<CreateProductDto>>();
        validCreateProd.Setup(v => v.ValidateAsync(It.IsAny<CreateProductDto>(), It.IsAny<CancellationToken>())).ReturnsAsync(new ValidationResult());
        var validUpdateProd = new Mock<IValidator<UpdateProductDto>>();

        var productSvc = new ProductService(
            new GenericRepository<Product>(_dbContext),
            new GenericRepository<Category>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new UnitOfWork(_dbContext),
            MockUser(10, 1, RoleConstants.Admin),
            MockClock(),
            validCreateProd.Object,
            validUpdateProd.Object,
            NullLogger<ProductService>.Instance,
            sadminSub);

        (await productSvc.CreateProductAsync(new CreateProductDto(1, "Espresso", null, null, 100m, null, 5m, null, true))).Success.Should().BeTrue();
        (await productSvc.CreateProductAsync(new CreateProductDto(1, "Latte", null, null, 150m, null, 5m, null, true))).Success.Should().BeTrue();

        var thirdProd = await productSvc.CreateProductAsync(new CreateProductDto(1, "Mocha", null, null, 180m, null, 5m, null, true));
        thirdProd.Success.Should().BeFalse();
        thirdProd.Message.Should().Contain("Product catalog limit reached (2/2)");

        // Cashier seat limit test (MaxCashierUsers = 1)
        _dbContext.Users.Add(new User { AppId = 1, CompanyId = 1, ShopId = 1, RoleId = 3, Username = "c1", FullName = "C1", PasswordHash = "h", IsActive = true });
        await _dbContext.SaveChangesAsync();

        var seatCheck = await sadminSub.EnsureCanAddCashierAsync(1);
        seatCheck.Success.Should().BeFalse();
        seatCheck.Message.Should().Contain("Cashier limit reached (1/1)");
    }

    [Fact]
    public async Task LifecycleSweep_TransitionsTrialExpiryAndRenewalDue_AndAdminCannotReadOtherTenant()
    {
        var sadminSub = CreateService(MockUser(1, 0, RoleConstants.SAdmin));
        var trialPlan = (await sadminSub.CreatePlanAsync(new CreateSubscriptionPlanDto(
            PlanCode: "TRIAL_7",
            PlanName: "7 Day Trial",
            Description: null,
            PlanType: SubscriptionPlanType.FreeTrial,
            MonthlyPrice: 0m,
            YearlyPrice: 0m,
            TrialDurationDays: 7,
            MaxCashierUsers: 2,
            MaxProducts: 50))).Data!;

        var monthlyPlan = (await sadminSub.CreatePlanAsync(new CreateSubscriptionPlanDto(
            PlanCode: "MONTHLY_PRO",
            PlanName: "Monthly Pro",
            Description: null,
            PlanType: SubscriptionPlanType.Monthly,
            MonthlyPrice: 999m,
            YearlyPrice: 9990m,
            TrialDurationDays: 14,
            MaxCashierUsers: 10,
            MaxProducts: 1000))).Data!;

        // Tenant 1 starts 7-day trial, Tenant 2 gets monthly subscription
        (await sadminSub.StartTrialForTenantAsync(1, trialPlan.Id)).Success.Should().BeTrue();
        (await sadminSub.AssignPlanBySAdminAsync(2, new AssignTenantPlanDto(monthlyPlan.Id, SubscriptionBillingCycle.Monthly))).Success.Should().BeTrue();

        // Cross-tenant isolation: Tenant 1 Admin cannot read Tenant 2 subscription
        var tenant1Sub = CreateService(MockUser(10, 1, RoleConstants.Admin));
        var crossRead = await tenant1Sub.GetTenantSubscriptionByCompanyIdAsync(2);
        crossRead.Success.Should().BeFalse();

        // Advance clock 8 days -> Tenant 1 trial expires (TrialEndsAt + 7d passed), Tenant 2 still Active
        _utcNow = _utcNow.AddDays(8);
        var sweep1 = await sadminSub.ProcessLifecycleAndRemindersAsync();
        sweep1.TrialsExpired.Should().Be(1);

        var t1After = await sadminSub.GetTenantSubscriptionByCompanyIdAsync(1);
        t1After.Data!.Status.Should().Be(TenantStatus.Expired);

        // Extend expired trial by 5 days via SAdmin
        var ext = await sadminSub.ExtendTrialAsync(1, new ExtendTrialDto(5, "Customer requested extension"));
        ext.Success.Should().BeTrue();
        ext.Data!.Status.Should().Be(TenantStatus.TrialActive);
        ext.Data.RemainingTrialDays.Should().Be(5);
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _cache.Dispose();
    }
}
