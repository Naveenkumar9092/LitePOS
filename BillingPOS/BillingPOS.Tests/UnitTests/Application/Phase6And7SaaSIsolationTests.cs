using System.Text.Json;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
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

public class Phase6And7SaaSIsolationTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;
    private readonly MemoryCache _cache = new(new MemoryCacheOptions());

    public Phase6And7SaaSIsolationTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_P6P7_{Guid.NewGuid()}")
            .Options;
        _dbContext = new BillingPOSDbContext(options);

        _dbContext.Companies.AddRange(
            new Company { Id = 1, AppId = 1, TenantCode = "C1", CompanyName = "Shop 1", Email = "1@s.com", MobileNumber = "9000000001", IsActive = true },
            new Company { Id = 2, AppId = 1, TenantCode = "C2", CompanyName = "Shop 2", Email = "2@s.com", MobileNumber = "9000000002", IsActive = true }
        );
        _dbContext.Shops.AddRange(
            new Shop { Id = 1, AppId = 1, CompanyId = 1, ShopName = "Shop 1 Main", IsActive = true, IsDefault = true },
            new Shop { Id = 2, AppId = 1, CompanyId = 2, ShopName = "Shop 2 Main", IsActive = true, IsDefault = true }
        );
        _dbContext.SubscriptionPlans.Add(new SubscriptionPlan { Id = 1, PlanCode = "TRIAL", PlanName = "Trial", IsActive = true });
        _dbContext.TenantSubscriptions.Add(new TenantSubscription
        {
            Id = 1,
            CompanyId = 2,
            PlanId = 1,
            Status = TenantStatus.Expired,
            BillingCycle = SubscriptionBillingCycle.Trial,
            StartsAtUtc = DateTime.UtcNow.AddDays(-20),
            TrialEndsAtUtc = DateTime.UtcNow.AddDays(-6),
            CurrentPeriodStartUtc = DateTime.UtcNow.AddDays(-20),
            CurrentPeriodEndUtc = DateTime.UtcNow.AddDays(-6),
            GraceEndsAtUtc = DateTime.UtcNow.AddDays(-3),
            IsActive = true
        });
        _dbContext.SaveChanges();
    }

    private static ICurrentUserService MockUser(long companyId, string role)
    {
        var mock = new Mock<ICurrentUserService>();
        mock.SetupGet(x => x.IsAuthenticated).Returns(true);
        mock.SetupGet(x => x.UserId).Returns(companyId * 10);
        mock.SetupGet(x => x.CompanyId).Returns(companyId);
        mock.SetupGet(x => x.TenantId).Returns(companyId);
        mock.SetupGet(x => x.ShopId).Returns(companyId);
        mock.SetupGet(x => x.Role).Returns(role);
        mock.SetupGet(x => x.AppId).Returns(1);
        return mock.Object;
    }

    [Fact]
    public async Task HardwareService_PersistsReceiptDesignJsonPerTenant_IsolatedFromOtherTenants()
    {
        var clock = new Mock<IDateTimeService>();
        clock.SetupGet(x => x.UtcNow).Returns(DateTime.UtcNow);
        var createVal = new Mock<IValidator<CreatePrinterConfigurationDto>>();
        createVal.Setup(v => v.ValidateAsync(It.IsAny<CreatePrinterConfigurationDto>(), It.IsAny<CancellationToken>())).ReturnsAsync(new ValidationResult());
        var updateVal = new Mock<IValidator<UpdatePrinterConfigurationDto>>();
        updateVal.Setup(v => v.ValidateAsync(It.IsAny<UpdatePrinterConfigurationDto>(), It.IsAny<CancellationToken>())).ReturnsAsync(new ValidationResult());

        var svc1 = new HardwareService(
            new GenericRepository<PrinterConfiguration>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new UnitOfWork(_dbContext),
            clock.Object,
            createVal.Object,
            updateVal.Object,
            NullLogger<HardwareService>.Instance,
            MockUser(1, RoleConstants.Admin));

        using var designDoc = JsonDocument.Parse("{\"thankYouMessage\":\"Custom Tenant 1 Design\",\"showBarcode\":true}");
        var created = await svc1.CreatePrinterAsync(new CreatePrinterConfigurationDto(
            PrinterName: "Tenant1 58mm",
            ConnectionType: PrinterConnectionType.Bluetooth,
            BluetoothMacAddress: "66:32:35:57:B0:8D",
            PaperSize: PrinterPaperSize.Mm58,
            PrinterModel: "PMN-1.5-EC2518",
            FontSize: "small",
            PrintDensity: 3,
            PrintAlignment: "center",
            ReceiptDesign: designDoc.RootElement));

        created.ReceiptDesign.Should().NotBeNull();
        created.ReceiptDesign!.Value.GetProperty("thankYouMessage").GetString().Should().Be("Custom Tenant 1 Design");

        // Tenant 2 must NOT see Tenant 1's printer or ReceiptDesign
        var svc2 = new HardwareService(
            new GenericRepository<PrinterConfiguration>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new UnitOfWork(_dbContext),
            clock.Object,
            createVal.Object,
            updateVal.Object,
            NullLogger<HardwareService>.Instance,
            MockUser(2, RoleConstants.Admin));

        (await svc2.GetPrintersAsync()).Should().BeEmpty();
    }

    [Fact]
    public async Task SyncService_BlocksOfflineSyncPush_WhenTenantSubscriptionExpiredPastGrace()
    {
        var clock = new Mock<IDateTimeService>();
        clock.SetupGet(x => x.UtcNow).Returns(DateTime.UtcNow);
        var user2 = MockUser(2, RoleConstants.Admin);

        var subSvc = new SubscriptionService(
            new GenericRepository<SubscriptionPlan>(_dbContext),
            new GenericRepository<TenantSubscription>(_dbContext),
            new GenericRepository<SubscriptionInvoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<User>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new UnitOfWork(_dbContext),
            user2,
            clock.Object,
            NullLogger<SubscriptionService>.Instance,
            null,
            _cache);

        var syncSvc = new SyncService(
            new GenericRepository<Device, string>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Customer>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<Category>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            new GenericRepository<Tax>(_dbContext),
            new GenericRepository<HsnSac>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new GenericRepository<SyncAuditLog>(_dbContext),
            new UnitOfWork(_dbContext),
            user2,
            clock.Object,
            NullLogger<SyncService>.Instance,
            subSvc);

        var act = async () => await syncSvc.PushSyncBatchAsync(new SyncPushRequestDto(
            DeviceId: "DEV-EXPIRED-2",
            AppVersion: "2.0.0",
            ClientSyncTimestampUtc: DateTime.UtcNow,
            Customers: new List<SyncCustomerPushDto>(),
            Invoices: new List<SyncInvoicePushDto>()));

        await act.Should().ThrowAsync<UnauthorizedAccessException>()
            .WithMessage("*Subscription expired*");
    }

    public void Dispose()
    {
        _dbContext.Dispose();
        _cache.Dispose();
    }
}
