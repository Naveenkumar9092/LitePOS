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

public class Phase1TenantIsolationTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;

    public Phase1TenantIsolationTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase(databaseName: $"BillingPOS_Phase1Isolation_{Guid.NewGuid()}")
            .Options;

        _dbContext = new BillingPOSDbContext(options);
        SeedData();
    }

    private void SeedData()
    {
        _dbContext.Companies.AddRange(
            new Company { Id = 1, AppId = 1, CompanyName = "Alpha Co", IsActive = true },
            new Company { Id = 2, AppId = 1, CompanyName = "Beta Co", IsActive = true }
        );
        _dbContext.Shops.AddRange(
            new Shop { Id = 1, AppId = 1, CompanyId = 1, ShopName = "Alpha Branch 1", IsActive = true, IsDefault = true },
            new Shop { Id = 2, AppId = 1, CompanyId = 2, ShopName = "Beta Branch 1", IsActive = true, IsDefault = true }
        );
        _dbContext.Categories.AddRange(
            new Category { Id = 1, CompanyId = 1, CategoryName = "Alpha Drinks", DisplayOrder = 1, IsActive = true },
            new Category { Id = 2, CompanyId = 2, CategoryName = "Beta Snacks", DisplayOrder = 1, IsActive = true }
        );
        _dbContext.Customers.AddRange(
            new Customer { Id = 1, CompanyId = 1, CustomerName = "Alice Alpha", MobileNumber = "9000000001", IsActive = true },
            new Customer { Id = 2, CompanyId = 2, CustomerName = "Bob Beta", MobileNumber = "9000000002", IsActive = true }
        );
        _dbContext.Taxes.AddRange(
            new Tax { Id = 1, CompanyId = 1, TaxName = "GST 5%", RatePercentage = 5m, IsActive = true },
            new Tax { Id = 2, CompanyId = 2, TaxName = "GST 18%", RatePercentage = 18m, IsActive = true }
        );
        _dbContext.PrinterConfigurations.AddRange(
            new PrinterConfiguration { Id = 1, CompanyId = 1, ShopId = 1, PrinterName = "Alpha Printer", IsActive = true, IsDefault = true },
            new PrinterConfiguration { Id = 2, CompanyId = 2, ShopId = 2, PrinterName = "Beta Printer", IsActive = true, IsDefault = true }
        );
        _dbContext.SaveChanges();
    }

    private static ICurrentUserService MockUser(long userId, long companyId, long shopId, string role)
    {
        var mock = new Mock<ICurrentUserService>();
        mock.SetupGet(x => x.IsAuthenticated).Returns(true);
        mock.SetupGet(x => x.UserId).Returns(userId);
        mock.SetupGet(x => x.CompanyId).Returns(companyId);
        mock.SetupGet(x => x.TenantId).Returns(companyId > 0 ? companyId : (long?)null);
        mock.SetupGet(x => x.ShopId).Returns(shopId);
        mock.SetupGet(x => x.Role).Returns(role);
        mock.SetupGet(x => x.IsSAdmin).Returns(string.Equals(role, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase));
        mock.SetupGet(x => x.AppId).Returns(1);
        return mock.Object;
    }

    private static IDateTimeService MockDateTime()
    {
        var mock = new Mock<IDateTimeService>();
        mock.SetupGet(x => x.UtcNow).Returns(DateTime.UtcNow);
        mock.SetupGet(x => x.Now).Returns(DateTime.Now);
        return mock.Object;
    }

    private static IValidator<T> ValidMock<T>()
    {
        var mock = new Mock<IValidator<T>>();
        mock.Setup(v => v.ValidateAsync(It.IsAny<T>(), It.IsAny<CancellationToken>()))
            .ReturnsAsync(new ValidationResult());
        return mock.Object;
    }

    [Fact]
    public async Task CategoryService_IsolatesCategoriesAndCache_ByCompanyId()
    {
        var cache = new MemoryCache(new MemoryCacheOptions());
        var uow = new UnitOfWork(_dbContext);
        var dt = MockDateTime();

        var serviceCo1 = new CategoryService(
            new GenericRepository<Category>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            uow,
            dt,
            ValidMock<CreateCategoryDto>(),
            ValidMock<UpdateCategoryDto>(),
            ValidMock<UpdateCategorySortOrderDto>(),
            NullLogger<CategoryService>.Instance,
            cache,
            MockUser(10, 1, 1, RoleConstants.Admin));

        var serviceCo2 = new CategoryService(
            new GenericRepository<Category>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            uow,
            dt,
            ValidMock<CreateCategoryDto>(),
            ValidMock<UpdateCategoryDto>(),
            ValidMock<UpdateCategorySortOrderDto>(),
            NullLogger<CategoryService>.Instance,
            cache,
            MockUser(20, 2, 2, RoleConstants.Admin));

        var co1Cats = await serviceCo1.GetCategoriesAsync();
        var co2Cats = await serviceCo2.GetCategoriesAsync();

        co1Cats.Data!.Should().ContainSingle(c => c.CategoryName == "Alpha Drinks");
        co2Cats.Data!.Should().ContainSingle(c => c.CategoryName == "Beta Snacks");

        var crossGet = await serviceCo1.GetCategoryByIdAsync(2);
        crossGet.Success.Should().BeFalse();

        var crossDelete = await serviceCo1.DeleteCategoryAsync(2);
        crossDelete.Success.Should().BeFalse();
    }

    [Fact]
    public async Task CustomerService_IsolatesCustomers_ByCompanyId()
    {
        var uow = new UnitOfWork(_dbContext);
        var serviceCo1 = new CustomerService(
            new GenericRepository<Customer>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            uow,
            MockDateTime(),
            MockUser(10, 1, 1, RoleConstants.Admin),
            ValidMock<CreateCustomerDto>(),
            ValidMock<UpdateCustomerDto>(),
            NullLogger<CustomerService>.Instance);

        var paged = await serviceCo1.GetCustomersAsync(new CustomerFilterDto());
        paged.Items.Should().ContainSingle(c => c.CustomerName == "Alice Alpha");

        var lookup = await serviceCo1.LookupCustomersAsync("Bob");
        lookup.Should().BeEmpty();

        var crossAct = async () => await serviceCo1.GetCustomerByIdAsync(2);
        await crossAct.Should().ThrowAsync<KeyNotFoundException>();
    }

    [Fact]
    public async Task GstService_IsolatesTaxesAndCache_ByCompanyId()
    {
        var cache = new MemoryCache(new MemoryCacheOptions());
        var uow = new UnitOfWork(_dbContext);
        var serviceCo1 = new GstService(
            new GenericRepository<Tax>(_dbContext),
            new GenericRepository<HsnSac>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new GenericRepository<CreditNote>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            uow,
            MockDateTime(),
            MockUser(10, 1, 1, RoleConstants.Admin),
            ValidMock<CreateTaxDto>(),
            ValidMock<UpdateTaxDto>(),
            ValidMock<CreateHsnSacDto>(),
            ValidMock<UpdateGstConfigurationDto>(),
            ValidMock<CreateCreditNoteDto>(),
            NullLogger<GstService>.Instance,
            cache);

        var serviceCo2 = new GstService(
            new GenericRepository<Tax>(_dbContext),
            new GenericRepository<HsnSac>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new GenericRepository<CreditNote>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Product>(_dbContext),
            uow,
            MockDateTime(),
            MockUser(20, 2, 2, RoleConstants.Admin),
            ValidMock<CreateTaxDto>(),
            ValidMock<UpdateTaxDto>(),
            ValidMock<CreateHsnSacDto>(),
            ValidMock<UpdateGstConfigurationDto>(),
            ValidMock<CreateCreditNoteDto>(),
            NullLogger<GstService>.Instance,
            cache);

        var co1Taxes = await serviceCo1.GetTaxesAsync();
        var co2Taxes = await serviceCo2.GetTaxesAsync();

        co1Taxes.Should().ContainSingle(t => t.TaxName == "GST 5%");
        co2Taxes.Should().ContainSingle(t => t.TaxName == "GST 18%");
    }

    [Fact]
    public async Task HardwareService_IsolatesPrinters_ByCompanyId()
    {
        var uow = new UnitOfWork(_dbContext);
        var serviceCo1 = new HardwareService(
            new GenericRepository<PrinterConfiguration>(_dbContext),
            new GenericRepository<Invoice>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            uow,
            MockDateTime(),
            ValidMock<CreatePrinterConfigurationDto>(),
            ValidMock<UpdatePrinterConfigurationDto>(),
            NullLogger<HardwareService>.Instance,
            MockUser(10, 1, 1, RoleConstants.Admin));

        var printers = await serviceCo1.GetPrintersAsync();
        printers.Should().ContainSingle(p => p.PrinterName == "Alpha Printer");

        var crossPrinter = await serviceCo1.GetPrinterByIdAsync(2);
        crossPrinter.Should().BeNull();

        var crossDelete = await serviceCo1.DeletePrinterAsync(2);
        crossDelete.Should().BeFalse();
    }

    [Fact]
    public async Task DbContext_GlobalQueryFilter_IsolatesTenants_AndFailsClosedWithoutTenantId()
    {
        var dbName = $"BillingPOS_GlobalFilter_{Guid.NewGuid()}";
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase(dbName)
            .Options;

        await using (var seedDb = new BillingPOSDbContext(options))
        {
            seedDb.Customers.AddRange(
                new Customer { Id = 1, CompanyId = 1, CustomerName = "T1 Cust", MobileNumber = "9111111111", IsActive = true },
                new Customer { Id = 2, CompanyId = 2, CustomerName = "T2 Cust", MobileNumber = "9222222222", IsActive = true }
            );
            seedDb.CashRegisters.AddRange(
                new CashRegister { Id = 1, CompanyId = 1, ShopId = 1, CashierId = 10, CashierUsername = "c1", DeviceId = "D1", OpeningFloat = 500, IsOpen = true },
                new CashRegister { Id = 2, CompanyId = 2, ShopId = 2, CashierId = 20, CashierUsername = "c2", DeviceId = "D2", OpeningFloat = 900, IsOpen = true }
            );
            await seedDb.SaveChangesAsync();
        }

        await using (var tenant1Db = new BillingPOSDbContext(options, MockDateTime(), MockUser(10, 1, 1, RoleConstants.Admin)))
        {
            var t1Customers = await tenant1Db.Customers.ToListAsync();
            t1Customers.Should().ContainSingle(c => c.CustomerName == "T1 Cust");

            var t1Registers = await tenant1Db.CashRegisters.ToListAsync();
            t1Registers.Should().ContainSingle(r => r.OpeningFloat == 500);
        }

        await using (var missingTenantDb = new BillingPOSDbContext(options, MockDateTime(), MockUser(10, 0, 0, RoleConstants.Admin)))
        {
            (await missingTenantDb.Customers.ToListAsync()).Should().BeEmpty();
            (await missingTenantDb.CashRegisters.ToListAsync()).Should().BeEmpty();
        }

        await using (var sadminDb = new BillingPOSDbContext(options, MockDateTime(), MockUser(1, 0, 0, RoleConstants.SAdmin)))
        {
            (await sadminDb.Customers.ToListAsync()).Should().HaveCount(2);
            (await sadminDb.CashRegisters.ToListAsync()).Should().HaveCount(2);
        }
    }

    [Fact]
    public async Task SyncService_PushSyncBatch_PreventsCrossTenantCustomerIdAndScopesAuditLog()
    {
        var syncServiceCo2 = new SyncService(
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
            MockUser(20, 2, 0, RoleConstants.Admin), // shopId omitted -> must resolve Beta Branch 1 (Id=2), never 1
            MockDateTime(),
            NullLogger<SyncService>.Instance);

        var pushDto = new SyncPushRequestDto(
            DeviceId: "TERM-BETA-01",
            AppVersion: "1.0.0",
            ClientSyncTimestampUtc: DateTime.UtcNow,
            Customers: new List<SyncCustomerPushDto>(),
            Invoices: new List<SyncInvoicePushDto>
            {
                new SyncInvoicePushDto(
                    InvoiceGuid: Guid.NewGuid(),
                    InvoiceNumber: "BETA-OFFLINE-001",
                    CustomerId: 1, // Customer 1 belongs to Alpha Co (CompanyId = 1)!
                    CustomerGuid: null,
                    CashierId: 20,
                    InvoiceDateUtc: DateTime.UtcNow,
                    SubTotal: 100m,
                    DiscountAmount: 0m,
                    TaxableAmount: 100m,
                    TaxAmount: 0m,
                    GrandTotal: 100m,
                    PaidAmount: 100m,
                    BalanceAmount: 0m,
                    PaymentStatus: PaymentStatus.Paid,
                    InvoiceStatus: InvoiceStatus.Completed,
                    Items: new List<SyncInvoiceItemPushDto>(),
                    Payments: new List<SyncPaymentPushDto>())
            });

        var result = await syncServiceCo2.PushSyncBatchAsync(pushDto);
        result.TotalProcessed.Should().Be(1);

        var savedInvoice = await _dbContext.Invoices.FirstAsync(i => i.InvoiceNumber == "BETA-OFFLINE-001");
        savedInvoice.CompanyId.Should().Be(2);
        savedInvoice.ShopId.Should().Be(2);
        savedInvoice.CustomerId.Should().BeNull(); // Cross-tenant customer ID stripped

        var audit = await _dbContext.SyncAuditLogs.FirstAsync(a => a.DeviceId == "TERM-BETA-01");
        audit.CompanyId.Should().Be(2);
        audit.ShopId.Should().Be(2);
    }

    [Fact]
    public async Task CompanyService_UpdateCompanyStatusAsync_UpdatesTenantStatusAndInvalidatesCache()
    {
        var cache = new MemoryCache(new MemoryCacheOptions());
        cache.Set("tenant_status_2", (true, TenantStatus.Active));

        var companyService = new CompanyService(
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<Shop>(_dbContext),
            new UnitOfWork(_dbContext),
            MockUser(1, 0, 0, RoleConstants.SAdmin),
            ValidMock<CompanySetupRequestDto>(),
            ValidMock<UpdateCompanyProfileDto>(),
            ValidMock<UpdateShopConfigurationDto>(),
            cache);

        var updated = await companyService.UpdateCompanyStatusAsync(2, false);
        updated.Should().BeTrue();

        var betaCo = await _dbContext.Companies.FindAsync(2L);
        betaCo!.IsActive.Should().BeFalse();
        betaCo.TenantStatus.Should().Be(TenantStatus.Suspended);
        cache.TryGetValue("tenant_status_2", out _).Should().BeFalse();
    }

    public void Dispose()
    {
        _dbContext.Dispose();
    }
}
