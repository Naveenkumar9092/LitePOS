using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Application.Services;
using BillingPOS.Application.Validators;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using BillingPOS.Infrastructure.Repositories;
using BillingPOS.Infrastructure.Services;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Distributed;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Moq;

namespace BillingPOS.Tests.UnitTests.Application;

public class AuthQuickFlowTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _memCache = new(new MemoryCacheOptions());
    private readonly IDistributedCache _distCache = new MemoryDistributedCache(Options.Create(new MemoryDistributedCacheOptions()));

    public AuthQuickFlowTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_AuthQuickFlow_{Guid.NewGuid()}")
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
        mock.SetupGet(x => x.UtcNow).Returns(new DateTime(2026, 12, 14, 12, 0, 0, DateTimeKind.Utc));
        mock.SetupGet(x => x.Now).Returns(new DateTime(2026, 12, 14, 17, 30, 0));
        return mock.Object;
    }

    private AuthService CreateAuthService(bool isDevelopment = true, bool useDistributedCache = true)
    {
        var clock = MockClock();
        var currentUserMock = new Mock<ICurrentUserService>();
        currentUserMock.SetupGet(x => x.IsAuthenticated).Returns(false);

        var subSvc = new SubscriptionService(
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SubscriptionInvoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new UnitOfWork(_dbContext),
            currentUserMock.Object,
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
                ["JwtSettings:AccessTokenExpirationMinutes"] = "60",
            })
            .Build();

        var envMock = new Mock<IAppEnvironment>();
        envMock.SetupGet(e => e.IsDevelopment).Returns(isDevelopment);
        envMock.SetupGet(e => e.IsProduction).Returns(!isDevelopment);

        var platformCfg = new PlatformConfigService(
            new GenericRepository<PlatformCommunicationConfig>(_dbContext),
            new UnitOfWork(_dbContext),
            currentUserMock.Object,
            clock,
            _memCache,
            NullLogger<PlatformConfigService>.Instance);

        return new AuthService(
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Role, int>(_dbContext),
            new GenericRepository<RolePermission, int>(_dbContext),
            new GenericRepository<Permission, int>(_dbContext),
            new GenericRepository<RefreshToken>(_dbContext),
            new GenericRepository<UserSession>(_dbContext),
            new GenericRepository<LoginAuditLog>(_dbContext),
            new UnitOfWork(_dbContext),
            new PasswordHasher(),
            new JwtTokenService(jwtCfg),
            new LoginRequestValidator(),
            new ChangePasswordValidator(),
            new ForgotPasswordValidator(),
            memoryCache: _memCache,
            companyRepository: new GenericRepository<Company>(_dbContext),
            shopRepository: new GenericRepository<Shop>(_dbContext),
            gstConfigRepository: new GenericRepository<GstConfiguration>(_dbContext),
            preferenceRepository: new GenericRepository<ShopPreference>(_dbContext),
            subscriptionService: subSvc,
            dateTimeService: clock,
            distributedCache: useDistributedCache ? _distCache : null,
            appEnvironment: envMock.Object,
            platformConfigService: platformCfg,
            monitoringService: null,
            logger: NullLogger<AuthService>.Instance);
    }

    [Fact]
    public async Task CheckEmail_VerifyOtp_QuickSignup_And_EmailPinLogin_Succeeds()
    {
        var authSvc = CreateAuthService(isDevelopment: true);
        const string email = "Owner@NewShop.in";
        const string normalizedEmail = "owner@newshop.in";

        // 1. Check email without sending OTP
        var preCheck = await authSvc.CheckEmailAsync(new CheckEmailRequestDto(email, SendOtpIfNew: false));
        preCheck.Success.Should().BeTrue();
        preCheck.Data!.Exists.Should().BeFalse();
        preCheck.Data.OtpSent.Should().BeFalse();

        // 2. Check email with sendOtpIfNew: true
        var checkRes = await authSvc.CheckEmailAsync(new CheckEmailRequestDto(email, SendOtpIfNew: true));
        checkRes.Success.Should().BeTrue();
        checkRes.Data!.Exists.Should().BeFalse();
        checkRes.Data.Email.Should().Be(normalizedEmail);
        checkRes.Data.OtpSent.Should().BeTrue();
        checkRes.Data.OtpLength.Should().Be(6);
        checkRes.Data.SandboxOtpPreview.Should().NotBeNullOrWhiteSpace();
        var otp = checkRes.Data.SandboxOtpPreview!;

        // 3. Invalid OTP rejected
        var badVerify = await authSvc.VerifyEmailOtpAsync(new VerifyEmailOtpRequestDto(email, "000000"));
        badVerify.Success.Should().BeFalse();

        // 4. Valid OTP succeeds and preserves OTP for quick-signup
        var verifyRes = await authSvc.VerifyEmailOtpAsync(new VerifyEmailOtpRequestDto(email, otp));
        verifyRes.Success.Should().BeTrue();

        // 5. Invalid PIN (<4 digits or non-numeric <6 chars) rejected
        var badPinSignup = await authSvc.QuickSignupAsync(new QuickSignupRequestDto(
            Email: email,
            Otp: otp,
            Pin: "123",
            ShopName: "Sunrise Bakery"));
        badPinSignup.Success.Should().BeFalse();

        // 6. Quick signup with 4-digit PIN succeeds, initializes Company + Shop + User + Trial
        var signupRes = await authSvc.QuickSignupAsync(new QuickSignupRequestDto(
            Email: email,
            Otp: otp,
            Pin: "4829",
            ShopName: "Sunrise Bakery",
            OwnerName: "Asha",
            MobileNumber: "9876543210"));
        signupRes.Success.Should().BeTrue();
        signupRes.Data!.AccessToken.Should().NotBeNullOrEmpty();
        signupRes.Data.RefreshToken.Should().NotBeNullOrEmpty();
        signupRes.Data.User.Email.Should().Be(normalizedEmail);
        signupRes.Data.User.RoleName.Should().Be(RoleConstants.Admin);
        signupRes.Data.User.ShopName.Should().Be("Sunrise Bakery");

        (await _dbContext.Companies.CountAsync(c => c.Email == normalizedEmail)).Should().Be(1);
        (await _dbContext.Shops.CountAsync()).Should().Be(1);
        (await _dbContext.TenantSubscriptions.CountAsync()).Should().Be(1);

        // 7. Subsequent check-email reports Exists = true and does not send signup OTP
        var existingCheck = await authSvc.CheckEmailAsync(new CheckEmailRequestDto(email, SendOtpIfNew: true));
        existingCheck.Success.Should().BeTrue();
        existingCheck.Data!.Exists.Should().BeTrue();
        existingCheck.Data.OtpSent.Should().BeFalse();
        existingCheck.Data.SandboxOtpPreview.Should().BeNull();

        // 8. Login using Email + 4-digit PIN succeeds
        var loginOk = await authSvc.LoginAsync(new LoginRequestDto(email, "4829"));
        loginOk.Success.Should().BeTrue();
        loginOk.Data!.AccessToken.Should().NotBeNullOrEmpty();

        // 9. Wrong PIN rejected
        var loginBad = await authSvc.LoginAsync(new LoginRequestDto(email, "9999"));
        loginBad.Success.Should().BeFalse();
    }

    [Fact]
    public async Task CheckEmail_ProductionWithoutSmtp_DoesNotLeakOtp()
    {
        var authSvc = CreateAuthService(isDevelopment: false);
        var res = await authSvc.CheckEmailAsync(new CheckEmailRequestDto("prod@shop.in", SendOtpIfNew: true));

        res.Success.Should().BeTrue();
        res.Data!.Exists.Should().BeFalse();
        res.Data.OtpSent.Should().BeFalse();
        res.Data.SandboxOtpPreview.Should().BeNull();
    }

    [Fact]
    public async Task ForgotPasswordOtp_And_ResetWithPin_UpdatesHash_AndRevokesTokens()
    {
        var authSvc = CreateAuthService(isDevelopment: true);
        const string email = "reset@cafe.in";

        var checkRes = await authSvc.CheckEmailAsync(new CheckEmailRequestDto(email, SendOtpIfNew: true));
        var regOtp = checkRes.Data!.SandboxOtpPreview!;
        var signup = await authSvc.QuickSignupAsync(new QuickSignupRequestDto(email, regOtp, "1234", "Reset Cafe"));
        signup.Success.Should().BeTrue();
        var userId = signup.Data!.User.Id;

        // Unknown email fails
        var unknownReset = await authSvc.SendForgotPasswordOtpAsync(new ForgotPasswordOtpRequestDto("missing@cafe.in"));
        unknownReset.Success.Should().BeFalse();

        // Send reset OTP for active user
        var sendReset = await authSvc.SendForgotPasswordOtpAsync(new ForgotPasswordOtpRequestDto(email));
        sendReset.Success.Should().BeTrue();
        sendReset.Data!.Sent.Should().BeTrue();
        sendReset.Data.SandboxOtpPreview.Should().NotBeNullOrWhiteSpace();
        var resetOtp = sendReset.Data.SandboxOtpPreview!;

        // Mismatched confirm PIN fails
        var mismatch = await authSvc.ResetPasswordWithOtpAsync(new ResetPasswordWithOtpDto(email, resetOtp, "5678", "9999"));
        mismatch.Success.Should().BeFalse();

        // Wrong OTP fails
        var badOtp = await authSvc.ResetPasswordWithOtpAsync(new ResetPasswordWithOtpDto(email, "000000", "5678", "5678"));
        badOtp.Success.Should().BeFalse();

        // Valid reset succeeds
        var resetOk = await authSvc.ResetPasswordWithOtpAsync(new ResetPasswordWithOtpDto(email, resetOtp, "5678", "5678"));
        resetOk.Success.Should().BeTrue();

        // OTP is consumed and cannot be reused
        var reuseOtp = await authSvc.ResetPasswordWithOtpAsync(new ResetPasswordWithOtpDto(email, resetOtp, "1111", "1111"));
        reuseOtp.Success.Should().BeFalse();

        // Previous refresh tokens and sessions are revoked
        (await _dbContext.RefreshTokens.AnyAsync(t => t.UserId == userId && t.RevokedAtUtc == null)).Should().BeFalse();
        (await _dbContext.UserSessions.AnyAsync(s => s.UserId == userId && !s.IsRevoked)).Should().BeFalse();

        // Old PIN fails, new PIN succeeds
        (await authSvc.LoginAsync(new LoginRequestDto(email, "1234"))).Success.Should().BeFalse();
        (await authSvc.LoginAsync(new LoginRequestDto(email, "5678"))).Success.Should().BeTrue();
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _memCache.Dispose();
    }
}
