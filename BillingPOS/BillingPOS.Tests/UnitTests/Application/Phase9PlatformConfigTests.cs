using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Application.Services;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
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

public class Phase9PlatformConfigTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _memCache = new(new MemoryCacheOptions());
    private readonly IDistributedCache _distCache = new MemoryDistributedCache(Options.Create(new MemoryDistributedCacheOptions()));

    public Phase9PlatformConfigTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_Phase9Cfg_{Guid.NewGuid()}")
            .Options;
        _dbContext = new BillingPOSDbContext(options);
    }

    private static ICurrentUserService MockUser(string role)
    {
        var m = new Mock<ICurrentUserService>();
        m.SetupGet(x => x.IsAuthenticated).Returns(true);
        m.SetupGet(x => x.UserId).Returns(1);
        m.SetupGet(x => x.Username).Returns(role.ToLowerInvariant());
        m.SetupGet(x => x.Role).Returns(role);
        m.SetupGet(x => x.IsSAdmin).Returns(role == RoleConstants.SAdmin);
        return m.Object;
    }

    private static IDateTimeService MockClock()
    {
        var m = new Mock<IDateTimeService>();
        m.SetupGet(x => x.UtcNow).Returns(new DateTime(2026, 12, 12, 15, 30, 0, DateTimeKind.Utc));
        return m.Object;
    }

    private PlatformConfigService CreateService(string role) => new(
        new GenericRepository<PlatformCommunicationConfig>(_dbContext),
        new UnitOfWork(_dbContext),
        MockUser(role),
        MockClock(),
        _memCache,
        NullLogger<PlatformConfigService>.Instance);

    [Fact]
    public async Task PlatformConfig_MasksSecrets_AndPreservesExistingSecretsOnPartialUpdate()
    {
        var sadminSvc = CreateService(RoleConstants.SAdmin);

        // Tenant Admin must be denied
        var adminSvc = CreateService(RoleConstants.Admin);
        (await adminSvc.GetCommunicationConfigAsync()).Success.Should().BeFalse();

        // Save initial SMTP + SMS + WhatsApp + Razorpay credentials
        var saveRes = await sadminSvc.UpdateCommunicationConfigAsync(new UpdatePlatformCommunicationConfigDto(
            EmailEnabled: true,
            SmtpHost: "smtp.gmail.com",
            SmtpPort: 587,
            SmtpUseSsl: true,
            SmtpUsername: "noreply@listpos.in",
            SmtpPassword: "super_secret_smtp_password_99",
            SmtpFromEmail: "noreply@listpos.in",
            SmtpFromName: "ListPos Cloud",
            SmsEnabled: true,
            SmsProvider: "Msg91",
            SmsApiUrl: "https://control.msg91.com/api/v5/flow",
            SmsApiKey: "msg91_secret_api_key_88",
            SmsAuthToken: "msg91_auth_77",
            SmsSenderId: "LISTPS",
            SmsTemplateId: "DLT_1001",
            WhatsAppEnabled: true,
            WhatsAppProvider: "MetaCloud",
            WhatsAppApiUrl: "https://graph.facebook.com/v19.0/123456/messages",
            WhatsAppAccessToken: "EAAB_whatsapp_secret_token_66",
            WhatsAppPhoneNumberId: "123456",
            WhatsAppOtpTemplateName: "listpos_otp_auth",
            OtpPrimaryChannel: "AllEnabled",
            OtpFallbackToEmail: true,
            OtpLength: 4,
            OtpExpiryMinutes: 15,
            OtpMaxAttempts: 3,
            OtpSubjectTemplate: "Verify your ListPos store",
            RazorpayEnabled: true,
            RazorpayKeyId: "rzp_live_12345",
            RazorpayKeySecret: "rzp_secret_55",
            RazorpayWebhookSecret: "whsec_secret_44"));

        saveRes.Success.Should().BeTrue();
        saveRes.Data!.HasSmtpPassword.Should().BeTrue();
        saveRes.Data.SmtpPasswordMasked.Should().Be("••••d_99");
        saveRes.Data.HasSmsApiKey.Should().BeTrue();
        saveRes.Data.SmsApiKeyMasked.Should().Be("••••y_88");
        saveRes.Data.HasWhatsAppAccessToken.Should().BeTrue();
        saveRes.Data.WhatsAppAccessTokenMasked.Should().Be("••••n_66");
        saveRes.Data.HasRazorpayKeySecret.Should().BeTrue();
        saveRes.Data.RazorpayKeySecretMasked.Should().Be("••••t_55");

        // Subsequent update omitting secret values must preserve saved secrets unless Clear* flag is set
        var partialUpdate = await sadminSvc.UpdateCommunicationConfigAsync(new UpdatePlatformCommunicationConfigDto(
            EmailEnabled: true,
            SmtpHost: "smtp.gmail.com",
            SmtpPort: 465,
            SmtpUseSsl: true,
            SmtpUsername: "noreply@listpos.in",
            SmtpPassword: null,
            SmtpFromEmail: "noreply@listpos.in",
            SmtpFromName: "ListPos Cloud",
            SmsEnabled: true,
            SmsProvider: "Msg91",
            SmsApiUrl: "https://control.msg91.com/api/v5/flow",
            SmsApiKey: "",
            SmsAuthToken: null,
            SmsSenderId: "LISTPS",
            SmsTemplateId: "DLT_1001",
            WhatsAppEnabled: true,
            WhatsAppProvider: "MetaCloud",
            WhatsAppApiUrl: "https://graph.facebook.com/v19.0/123456/messages",
            WhatsAppAccessToken: null,
            WhatsAppPhoneNumberId: "123456",
            WhatsAppOtpTemplateName: "listpos_otp_auth",
            OtpPrimaryChannel: "Sms",
            OtpFallbackToEmail: true,
            OtpLength: 6,
            OtpExpiryMinutes: 10,
            OtpMaxAttempts: 5,
            OtpSubjectTemplate: "Verify your ListPos store",
            RazorpayEnabled: true,
            RazorpayKeyId: "rzp_live_12345",
            RazorpayKeySecret: null,
            RazorpayWebhookSecret: null,
            ClearRazorpayWebhookSecret: true));

        partialUpdate.Success.Should().BeTrue();
        partialUpdate.Data!.SmtpPort.Should().Be(465);
        partialUpdate.Data.HasSmtpPassword.Should().BeTrue();
        partialUpdate.Data.HasSmsApiKey.Should().BeTrue();
        partialUpdate.Data.HasWhatsAppAccessToken.Should().BeTrue();
        partialUpdate.Data.HasRazorpayKeySecret.Should().BeTrue();
        partialUpdate.Data.HasRazorpayWebhookSecret.Should().BeFalse();
    }

    [Fact]
    public async Task OnboardingService_HonorsDynamicOtpLengthFromPlatformConfig()
    {
        var sadminSvc = CreateService(RoleConstants.SAdmin);
        await sadminSvc.UpdateCommunicationConfigAsync(new UpdatePlatformCommunicationConfigDto(
            EmailEnabled: false,
            SmtpHost: null,
            SmtpPort: 587,
            SmtpUseSsl: true,
            SmtpUsername: null,
            SmtpPassword: null,
            SmtpFromEmail: null,
            SmtpFromName: "ListPos",
            SmsEnabled: false,
            SmsProvider: "GenericHttp",
            SmsApiUrl: null,
            SmsApiKey: null,
            SmsAuthToken: null,
            SmsSenderId: null,
            SmsTemplateId: null,
            WhatsAppEnabled: false,
            WhatsAppProvider: "MetaCloud",
            WhatsAppApiUrl: null,
            WhatsAppAccessToken: null,
            WhatsAppPhoneNumberId: null,
            WhatsAppOtpTemplateName: null,
            OtpPrimaryChannel: "Email",
            OtpFallbackToEmail: true,
            OtpLength: 4,
            OtpExpiryMinutes: 12,
            OtpMaxAttempts: 4,
            OtpSubjectTemplate: "OTP",
            RazorpayEnabled: false,
            RazorpayKeyId: null,
            RazorpayKeySecret: null,
            RazorpayWebhookSecret: null));

        var clock = MockClock();
        var user = MockUser(RoleConstants.Admin);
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
                ["JwtSettings:Audience"] = "ListPosTest"
            })
            .Build();

        var devEnv = new Mock<IAppEnvironment>();
        devEnv.SetupGet(e => e.IsDevelopment).Returns(true);
        devEnv.SetupGet(e => e.IsProduction).Returns(false);

        var onboarding = new TenantOnboardingService(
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
            new JwtTokenService(jwtCfg),
            user,
            clock,
            new UnitOfWork(_dbContext),
            _memCache,
            NullLogger<TenantOnboardingService>.Instance,
            monitoringService: null,
            distributedCache: _distCache,
            appEnvironment: devEnv.Object,
            platformConfigService: sadminSvc);

        var otpRes = await onboarding.SendRegistrationOtpAsync(new SendRegistrationOtpDto("otp4@cafe.in", "9876543210"));
        otpRes.Success.Should().BeTrue();
        otpRes.Data!.SandboxOtpPreview.Should().NotBeNull();
        otpRes.Data.SandboxOtpPreview!.Length.Should().Be(4);
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _memCache.Dispose();
    }
}
