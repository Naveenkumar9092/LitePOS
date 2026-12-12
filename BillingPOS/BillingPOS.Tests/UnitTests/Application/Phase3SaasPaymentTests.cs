using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Application.Services;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using BillingPOS.Infrastructure.Repositories;
using BillingPOS.Infrastructure.Services.SaasGateways;
using FluentAssertions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;

namespace BillingPOS.Tests.UnitTests.Application;

public class Phase3SaasPaymentTests : IDisposable
{
    private const string SandboxSecret = "test_sandbox_hmac_secret_2026";
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());
    private readonly IConfiguration _config;

    public Phase3SaasPaymentTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_Phase3Pay_{Guid.NewGuid()}")
            .Options;
        _dbContext = new BillingPOSDbContext(options);

        _config = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["SaasGateway:SandboxSecret"] = SandboxSecret
            })
            .Build();

        SeedData();
    }

    private void SeedData()
    {
        _dbContext.Companies.AddRange(
            new Company { Id = 1, AppId = 1, TenantCode = "TENANT-A", CompanyName = "Alpha Sweets", Email = "a@sweets.com", MobileNumber = "9000000001", IsActive = true },
            new Company { Id = 2, AppId = 1, TenantCode = "TENANT-B", CompanyName = "Beta Gelato", Email = "b@gelato.com", MobileNumber = "9000000002", IsActive = true }
        );
        _dbContext.SubscriptionPlans.Add(new SubscriptionPlan
        {
            Id = 1,
            PlanCode = "PRO_MONTHLY",
            PlanName = "Pro Monthly",
            PlanType = SubscriptionPlanType.Monthly,
            MonthlyPrice = 1499m,
            YearlyPrice = 14990m,
            TrialDurationDays = 14,
            MaxCashierUsers = 10,
            MaxProducts = 1000,
            IsActive = true
        });
        _dbContext.SaveChanges();
    }

    private static ICurrentUserService MockUser(long companyId, string role)
    {
        var mock = new Mock<ICurrentUserService>();
        mock.SetupGet(x => x.IsAuthenticated).Returns(true);
        mock.SetupGet(x => x.UserId).Returns(companyId > 0 ? companyId * 10 : 1);
        mock.SetupGet(x => x.CompanyId).Returns(companyId);
        mock.SetupGet(x => x.TenantId).Returns(companyId > 0 ? companyId : (long?)null);
        mock.SetupGet(x => x.Role).Returns(role);
        mock.SetupGet(x => x.IsSAdmin).Returns(role == RoleConstants.SAdmin);
        return mock.Object;
    }

    private static IDateTimeService MockClock()
    {
        var mock = new Mock<IDateTimeService>();
        var now = new DateTime(2026, 12, 12, 12, 0, 0, DateTimeKind.Utc);
        mock.SetupGet(x => x.UtcNow).Returns(now);
        mock.SetupGet(x => x.Now).Returns(now.ToLocalTime());
        return mock.Object;
    }

    private SaasPaymentService CreatePaymentService(long companyId, string role)
    {
        var user = MockUser(companyId, role);
        var clock = MockClock();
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
            _cache);

        var gateways = new ISaasPaymentGateway[]
        {
            new SandboxSaasPaymentGateway(_config),
            new RazorpaySaasPaymentGateway(_config)
        };

        return new SaasPaymentService(
            new GenericRepository<SaaSPaymentTransaction>(_dbContext),
            new GenericRepository<SaasWebhookEvent>(_dbContext),
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            subSvc,
            gateways,
            new UnitOfWork(_dbContext),
            user,
            clock,
            NullLogger<SaasPaymentService>.Instance);
    }

    [Fact]
    public async Task CheckoutVerify_EnforcesIdempotencyAndSignature_AndKeepsPosPaymentsIsolated()
    {
        var paySvc1 = CreatePaymentService(1, RoleConstants.Admin);
        var req = new InitiateSaasCheckoutDto(1, SubscriptionBillingCycle.Monthly, SaasGatewayProvider.Sandbox, "idem_key_001");

        var checkout1 = await paySvc1.InitiateCheckoutAsync(req);
        var checkout2 = await paySvc1.InitiateCheckoutAsync(req);

        checkout1.Success.Should().BeTrue();
        checkout2.Success.Should().BeTrue();
        checkout2.Data!.GatewayOrderId.Should().Be(checkout1.Data!.GatewayOrderId);

        // Tampered signature must fail
        var badVerify = await paySvc1.VerifyAndActivateAsync(new VerifySaasPaymentDto(
            checkout1.Data.TransactionId,
            checkout1.Data.GatewayOrderId,
            "pay_sbx_999",
            "invalid_signature_hex"));
        badVerify.Success.Should().BeFalse();

        // Valid HMAC signature activates subscription once
        var goodSig = HmacSignatureHelper.ComputeHmacSha256Hex($"{checkout1.Data.GatewayOrderId}|pay_sbx_999", SandboxSecret);
        var okVerify = await paySvc1.VerifyAndActivateAsync(new VerifySaasPaymentDto(
            checkout1.Data.TransactionId,
            checkout1.Data.GatewayOrderId,
            "pay_sbx_999",
            goodSig));
        okVerify.Success.Should().BeTrue();
        okVerify.Data!.Status.Should().Be(TenantStatus.Active);

        // Tenant 2 cannot see Tenant 1's SaaS payment history
        var paySvc2 = CreatePaymentService(2, RoleConstants.Admin);
        var t2History = await paySvc2.GetMyPaymentHistoryAsync();
        t2History.Data.Should().BeEmpty();

        // Tenant POS Payments table remains untouched
        (await _dbContext.Payments.AnyAsync()).Should().BeFalse();
    }

    [Fact]
    public async Task Webhook_ProtectsAgainstInvalidSignaturesAndDuplicateReplays_AndSAdminCanRefund()
    {
        var paySvc2 = CreatePaymentService(2, RoleConstants.Admin);
        var session = (await paySvc2.InitiateCheckoutAsync(new InitiateSaasCheckoutDto(1, SubscriptionBillingCycle.Yearly, SaasGatewayProvider.Sandbox, "idem_wh_001"))).Data!;

        var payload = $"{{\"eventId\":\"evt_wh_001\",\"event\":\"payment.captured\",\"orderId\":\"{session.GatewayOrderId}\",\"paymentId\":\"pay_wh_100\"}}";
        var validSig = HmacSignatureHelper.ComputeHmacSha256Hex(payload, SandboxSecret);

        // Reject forged webhook signature
        var forgedRes = await paySvc2.ProcessWebhookAsync(SaasGatewayProvider.Sandbox, payload, "tampered");
        forgedRes.Success.Should().BeFalse();

        // First valid delivery activates Tenant 2 subscription
        var firstDelivery = await paySvc2.ProcessWebhookAsync(SaasGatewayProvider.Sandbox, payload, validSig);
        firstDelivery.Success.Should().BeTrue();
        firstDelivery.Data!.IsDuplicate.Should().BeFalse();
        (await _dbContext.SubscriptionInvoices.CountAsync(i => i.CompanyId == 2)).Should().Be(1);

        // Replay delivery returns idempotent duplicate without second invoice
        var replayDelivery = await paySvc2.ProcessWebhookAsync(SaasGatewayProvider.Sandbox, payload, validSig);
        replayDelivery.Success.Should().BeTrue();
        replayDelivery.Data!.IsDuplicate.Should().BeTrue();
        (await _dbContext.SubscriptionInvoices.CountAsync(i => i.CompanyId == 2)).Should().Be(1);

        // SAdmin processes refund tracking cleanly
        var sadminPay = CreatePaymentService(0, RoleConstants.SAdmin);
        var refundRes = await sadminPay.RefundTransactionAsync(session.TransactionId, new RefundSaasPaymentDto(null, "Customer cancelled within 24h"));
        refundRes.Success.Should().BeTrue();
        refundRes.Data!.Status.Should().Be(SaasPaymentStatus.Refunded);
        refundRes.Data.RefundedAmount.Should().Be(14990m);
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _cache.Dispose();
    }
}
