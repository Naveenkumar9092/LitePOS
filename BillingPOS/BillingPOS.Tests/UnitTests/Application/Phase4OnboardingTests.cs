using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Application.Services;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using BillingPOS.Infrastructure.Repositories;
using BillingPOS.Infrastructure.Services;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;

namespace BillingPOS.Tests.UnitTests.Application;

public class Phase4OnboardingTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());

    public Phase4OnboardingTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_Phase4Onboard_{Guid.NewGuid()}")
            .Options;
        _dbContext = new BillingPOSDbContext(options);

        _dbContext.Roles.Add(new Role { Id = 2, Name = RoleConstants.Admin, Description = "Tenant Admin", IsActive = true });
        _dbContext.SubscriptionPlans.Add(new SubscriptionPlan
        {
            Id = 1,
            PlanCode = "FREE_TRIAL",
            PlanName = "14-Day Free Trial",
            PlanType = SubscriptionPlanType.FreeTrial,
            TrialDurationDays = 14,
            MaxCashierUsers = 2,
            MaxProducts = 100,
            IsActive = true
        });
        _dbContext.SaveChanges();
    }

    private static IDateTimeService MockClock()
    {
        var mock = new Mock<IDateTimeService>();
        mock.SetupGet(x => x.UtcNow).Returns(new DateTime(2026, 12, 12, 12, 0, 0, DateTimeKind.Utc));
        mock.SetupGet(x => x.Now).Returns(new DateTime(2026, 12, 12, 17, 30, 0));
        return mock.Object;
    }

    [Fact]
    public async Task RegisterTenant_VerifiesOtp_CreatesSingleShopTenantTrialAndChecklist()
    {
        var clock = MockClock();
        var userMock = new Mock<ICurrentUserService>();
        userMock.SetupGet(x => x.IsAuthenticated).Returns(false);

        var subSvc = new SubscriptionService(
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SubscriptionInvoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new UnitOfWork(_dbContext),
            userMock.Object,
            clock,
            NullLogger<SubscriptionService>.Instance,
            null,
            _cache);

        var jwtCfg = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["JwtSettings:Secret"] = "SuperSecretUnitTestKeyAtLeast32CharsLong!!",
                ["JwtSettings:Issuer"] = "ListPosTest",
                ["JwtSettings:Audience"] = "ListPosTest",
                ["JwtSettings:AccessTokenExpirationMinutes"] = "60",
            })
            .Build();
        var jwtSvc = new JwtTokenService(jwtCfg);

        var envMock = new Mock<IAppEnvironment>();
        envMock.SetupGet(e => e.IsDevelopment).Returns(true);
        envMock.SetupGet(e => e.IsProduction).Returns(false);

        var onboardingSvc = new TenantOnboardingService(
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<Shop>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Role, int>(_dbContext),
            new GenericRepository<RolePermission, int>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new GenericRepository<ShopPreference>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new GenericRepository<PrinterConfiguration>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<RefreshToken>(_dbContext),
            subSvc,
            new PasswordHasher(),
            jwtSvc,
            userMock.Object,
            clock,
            new UnitOfWork(_dbContext),
            _cache,
            NullLogger<TenantOnboardingService>.Instance,
            appEnvironment: envMock.Object);

        var otpRes = await onboardingSvc.SendRegistrationOtpAsync(new SendRegistrationOtpDto("owner@mocha.in", "9876500001"));
        otpRes.Success.Should().BeTrue();
        var otp = otpRes.Data!.SandboxOtpPreview!;

        // Reject invalid verification code
        var badReg = await onboardingSvc.RegisterTenantAsync(new PublicRegisterTenantDto(
            OwnerName: "Karthik",
            Email: "owner@mocha.in",
            MobileNumber: "9876500001",
            Username: "karthik_mocha",
            Password: "Password@123",
            ConfirmPassword: "Password@123",
            ShopName: "Mocha House Cafe",
            BusinessType: BusinessType.Cafe,
            AddressLine1: "12Anna Nagar",
            City: "Chennai",
            State: "Tamil Nadu",
            Pincode: "600040",
            VerificationCode: "000000"));
        badReg.Success.Should().BeFalse();

        // Valid OTP registration succeeds
        var regRes = await onboardingSvc.RegisterTenantAsync(new PublicRegisterTenantDto(
            OwnerName: "Karthik",
            Email: "owner@mocha.in",
            MobileNumber: "9876500001",
            Username: "karthik_mocha",
            Password: "Password@123",
            ConfirmPassword: "Password@123",
            ShopName: "Mocha House Cafe",
            BusinessType: BusinessType.Cafe,
            AddressLine1: "12 Anna Nagar",
            City: "Chennai",
            State: "Tamil Nadu",
            Pincode: "600040",
            GSTIN: "33ABCDE1234F1Z5",
            VerificationCode: otp));

        regRes.Success.Should().BeTrue();
        regRes.Data!.Subscription.Status.Should().Be(TenantStatus.TrialActive);
        regRes.Data.Subscription.RemainingTrialDays.Should().Be(14);
        regRes.Data.AuthSession.AccessToken.Should().NotBeNullOrEmpty();
        regRes.Data.AuthSession.User.RoleName.Should().Be(RoleConstants.Admin);
        regRes.Data.Checklist.TotalSteps.Should().Be(7);
        regRes.Data.Checklist.CompletedSteps.Should().Be(2); // Shop profile + GSTIN configured

        // Strictly ONE shop created for tenant
        (await _dbContext.Shops.CountAsync(s => s.CompanyId == regRes.Data.CompanyId)).Should().Be(1);
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _cache.Dispose();
    }
}
