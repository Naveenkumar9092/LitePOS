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
using BillingPOS.Infrastructure.Services.SaasGateways;
using FluentAssertions;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Distributed;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Moq;

namespace BillingPOS.Tests.UnitTests.Application;

public class Phase8AuditRegressionTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _memCache = new(new MemoryCacheOptions());
    private readonly IDistributedCache _distCache;

    public Phase8AuditRegressionTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_Phase8Audit_{Guid.NewGuid()}")
            .Options;
        _dbContext = new BillingPOSDbContext(options);
        _distCache = new MemoryDistributedCache(Options.Create(new MemoryDistributedCacheOptions()));

        _dbContext.Roles.Add(new Role { Id = 2, Name = RoleConstants.Admin, Description = "Admin", IsActive = true });
        _dbContext.Companies.AddRange(
            new Company { Id = 1, AppId = 1, TenantCode = "LP-01", CompanyName = "Cafe Alpha", Email = "a@a.com", MobileNumber = "9000000001", IsActive = true, TenantStatus = TenantStatus.Active },
            new Company { Id = 2, AppId = 1, TenantCode = "LP-02", CompanyName = "Cafe Beta", Email = "b@b.com", MobileNumber = "9000000002", IsActive = true, TenantStatus = TenantStatus.Active }
        );
        _dbContext.Shops.AddRange(
            new Shop { Id = 1, AppId = 1, CompanyId = 1, ShopName = "Alpha Main", AddressLine1 = "1 Main St", City = "Chennai", State = "TN", Pincode = "600001", ContactNumber = "9000000001", Email = "a@a.com", IsActive = true, IsDefault = true },
            new Shop { Id = 2, AppId = 1, CompanyId = 2, ShopName = "Beta Main", AddressLine1 = "2 Main St", City = "Chennai", State = "TN", Pincode = "600002", ContactNumber = "9000000002", Email = "b@b.com", IsActive = true, IsDefault = true }
        );
        _dbContext.SubscriptionPlans.Add(new SubscriptionPlan
        {
            Id = 1,
            PlanCode = "PRO_MO",
            PlanName = "Pro Monthly",
            PlanType = SubscriptionPlanType.Monthly,
            MonthlyPrice = 999m,
            YearlyPrice = 9990m,
            TrialDurationDays = 14,
            MaxCashierUsers = 5,
            MaxProducts = 500,
            IsActive = true
        });
        _dbContext.SaveChanges();
    }

    private static ICurrentUserService MockUser(long userId, long? companyId, string role, bool isAuthenticated = true)
    {
        var m = new Mock<ICurrentUserService>();
        m.SetupGet(x => x.IsAuthenticated).Returns(isAuthenticated);
        m.SetupGet(x => x.UserId).Returns(userId);
        m.SetupGet(x => x.CompanyId).Returns(companyId);
        m.SetupGet(x => x.TenantId).Returns(companyId);
        m.SetupGet(x => x.ShopId).Returns(companyId);
        m.SetupGet(x => x.Role).Returns(role);
        m.SetupGet(x => x.IsSAdmin).Returns(role == RoleConstants.SAdmin);
        return m.Object;
    }

    private static IDateTimeService MockClock()
    {
        var m = new Mock<IDateTimeService>();
        m.SetupGet(x => x.UtcNow).Returns(new DateTime(2026, 12, 12, 14, 0, 0, DateTimeKind.Utc));
        m.SetupGet(x => x.Now).Returns(new DateTime(2026, 12, 12, 19, 30, 0));
        return m.Object;
    }

    [Fact]
    public async Task ProductionEnvironment_NeverExposesSandboxOtpPreview_AndSharedDistributedCacheWorksAcrossInstances()
    {
        var clock = MockClock();
        var user = MockUser(0, null, RoleConstants.Admin, isAuthenticated: false);

        var subSvc = new SubscriptionService(
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SubscriptionInvoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new UnitOfWork(_dbContext),
            user,
            clock,
            NullLogger<SubscriptionService>.Instance,
            null,
            _memCache);

        var jwtCfg = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["JwtSettings:Secret"] = "SuperSecretUnitTestKeyAtLeast32CharsLong!!",
                ["JwtSettings:Issuer"] = "ListPosTest",
                ["JwtSettings:Audience"] = "ListPosTest",
            })
            .Build();
        var jwtSvc = new JwtTokenService(jwtCfg);

        var prodEnv = new Mock<IAppEnvironment>();
        prodEnv.SetupGet(e => e.IsDevelopment).Returns(false);
        prodEnv.SetupGet(e => e.IsProduction).Returns(true);

        // Instance A generates OTP in Production -> HTTP response MUST NOT leak OTP
        var instanceA = new TenantOnboardingService(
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
            user,
            clock,
            new UnitOfWork(_dbContext),
            new MemoryCache(new MemoryCacheOptions()),
            NullLogger<TenantOnboardingService>.Instance,
            monitoringService: null,
            distributedCache: _distCache,
            appEnvironment: prodEnv.Object);

        var otpRes = await instanceA.SendRegistrationOtpAsync(new SendRegistrationOtpDto("prod@store.com", "9888811111"));
        otpRes.Success.Should().BeTrue();
        otpRes.Data!.SandboxOtpPreview.Should().BeNull();

        // Shared distributed cache has the OTP stored for Instance B to verify
        var storedOtp = await _distCache.GetStringAsync("reg_otp_prod@store.com");
        storedOtp.Should().NotBeNullOrEmpty();

        // Instance B with its own isolated local MemoryCache validates via shared IDistributedCache
        var instanceB = new TenantOnboardingService(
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
            user,
            clock,
            new UnitOfWork(_dbContext),
            new MemoryCache(new MemoryCacheOptions()),
            NullLogger<TenantOnboardingService>.Instance,
            monitoringService: null,
            distributedCache: _distCache,
            appEnvironment: prodEnv.Object);

        var regRes = await instanceB.RegisterTenantAsync(new PublicRegisterTenantDto(
            OwnerName: "Prod Owner",
            Email: "prod@store.com",
            MobileNumber: "9888811111",
            Username: "prod_owner",
            Password: "Password@123",
            ConfirmPassword: "Password@123",
            ShopName: "Prod Espresso Bar",
            BusinessType: BusinessType.Cafe,
            AddressLine1: "1 High Rd",
            City: "Chennai",
            State: "Tamil Nadu",
            Pincode: "600001",
            VerificationCode: storedOtp!));

        regRes.Success.Should().BeTrue();
    }

    [Fact]
    public async Task DashboardService_FailsClosed_WhenAuthenticatedNonSAdminLacksCompanyId()
    {
        var svc = new DashboardService(
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Payment>(_dbContext),
            new GenericRepository<Order>(_dbContext),
            new GenericRepository<Customer>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Device, string>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<Shop>(_dbContext),
            new GenericRepository<LoginAuditLog>(_dbContext),
            MockUser(99, null, RoleConstants.Admin, isAuthenticated: true),
            MockClock());

        (await svc.GetAdminDashboardAsync()).Success.Should().BeFalse();
        (await svc.GetSalesSummaryAsync()).Success.Should().BeFalse();
        (await svc.GetPaymentSummaryAsync()).Success.Should().BeFalse();
        (await svc.GetRecentTransactionsAsync()).Success.Should().BeFalse();
    }

    [Fact]
    public async Task FullSaasRefund_VoidsSubscriptionInvoice_AndCancelsSubscription_AndArchiveRetainsRecords()
    {
        const string secret = "phase8_secret_hmac";
        var cfg = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?> { ["SaasGateway:SandboxSecret"] = secret })
            .Build();
        var clock = MockClock();
        var t1User = MockUser(10, 1, RoleConstants.Admin);

        var subSvc = new SubscriptionService(
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SubscriptionInvoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new UnitOfWork(_dbContext),
            t1User,
            clock,
            NullLogger<SubscriptionService>.Instance,
            null,
            _memCache);

        var paySvc = new SaasPaymentService(
            new GenericRepository<SaaSPaymentTransaction>(_dbContext),
            new GenericRepository<SaasWebhookEvent>(_dbContext),
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            subSvc,
            new ISaasPaymentGateway[] { new SandboxSaasPaymentGateway(cfg) },
            new UnitOfWork(_dbContext),
            t1User,
            clock,
            NullLogger<SaasPaymentService>.Instance,
            monitoringService: null,
            subscriptionInvoiceRepository: new GenericRepository<SubscriptionInvoice>(_dbContext));

        var session = (await paySvc.InitiateCheckoutAsync(new InitiateSaasCheckoutDto(1, SubscriptionBillingCycle.Monthly, SaasGatewayProvider.Sandbox, "p8_idem_1"))).Data!;
        var sig = HmacSignatureHelper.ComputeHmacSha256Hex($"{session.GatewayOrderId}|pay_p8_1", secret);
        var act = await paySvc.VerifyAndActivateAsync(new VerifySaasPaymentDto(session.TransactionId, session.GatewayOrderId, "pay_p8_1", sig));
        act.Success.Should().BeTrue();
        act.Data!.Status.Should().Be(TenantStatus.Active);

        // SAdmin processes full refund -> Invoice must become Void and subscription must cancel
        var sadminUser = MockUser(1, null, RoleConstants.SAdmin);
        var sadminPay = new SaasPaymentService(
            new GenericRepository<SaaSPaymentTransaction>(_dbContext),
            new GenericRepository<SaasWebhookEvent>(_dbContext),
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            subSvc,
            new ISaasPaymentGateway[] { new SandboxSaasPaymentGateway(cfg) },
            new UnitOfWork(_dbContext),
            sadminUser,
            clock,
            NullLogger<SaasPaymentService>.Instance,
            subscriptionInvoiceRepository: new GenericRepository<SubscriptionInvoice>(_dbContext));

        var refundRes = await sadminPay.RefundTransactionAsync(session.TransactionId, new RefundSaasPaymentDto(null, "Chargeback / full refund"));
        refundRes.Success.Should().BeTrue();

        var inv = await _dbContext.SubscriptionInvoices.FirstAsync(i => i.SaaSPaymentTransactionId == session.TransactionId);
        inv.Status.Should().Be(SubscriptionInvoiceStatus.Void);

        var sub = await _dbContext.TenantSubscriptions.FirstAsync(s => s.CompanyId == 1);
        sub.Status.Should().Be(TenantStatus.Cancelled);

        // Tenant Export & Archive Retention Check
        var validSetup = new Mock<IValidator<CompanySetupRequestDto>>();
        var validProf = new Mock<IValidator<UpdateCompanyProfileDto>>();
        var validShop = new Mock<IValidator<UpdateShopConfigurationDto>>();
        var compSvc = new CompanyService(
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<Shop>(_dbContext),
            new UnitOfWork(_dbContext),
            t1User,
            validSetup.Object,
            validProf.Object,
            validShop.Object,
            _memCache,
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Customer>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            subSvc);

        var exportDto = await compSvc.ExportTenantDataAsync();
        exportDto.CompanyProfile.CompanyId.Should().Be(1);
        exportDto.SubscriptionInvoices.Should().ContainSingle();

        var saasSvc = new SAdminSaasService(
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SaaSPaymentTransaction>(_dbContext),
            new GenericRepository<SupportAccessGrant>(_dbContext),
            sadminUser,
            clock,
            new UnitOfWork(_dbContext),
            cache: _memCache);

        var archiveRes = await saasSvc.ArchiveTenantWithRetentionAsync(2, "Account closed");
        archiveRes.Success.Should().BeTrue();
        archiveRes.Data!.Archived.Should().BeTrue();
        (await _dbContext.Companies.FindAsync(2L))!.IsActive.Should().BeFalse();
        (await _dbContext.Companies.FindAsync(2L))!.TenantStatus.Should().Be(TenantStatus.Cancelled);
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _memCache.Dispose();
    }
}
