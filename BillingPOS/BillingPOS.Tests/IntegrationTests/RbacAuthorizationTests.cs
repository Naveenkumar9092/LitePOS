using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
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
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Moq;

namespace BillingPOS.Tests.IntegrationTests;

public class RbacAuthorizationTests : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly WebApplicationFactory<Program> _factory;

    public RbacAuthorizationTests(WebApplicationFactory<Program> factory)
    {
        _factory = factory;
    }

    private string GenerateJwtForRole(long userId, string username, string role, long companyId, long? shopId)
    {
        using var scope = _factory.Services.CreateScope();
        var jwtService = scope.ServiceProvider.GetRequiredService<IJwtTokenService>();
        var user = new User
        {
            Id = userId,
            AppId = 1,
            CompanyId = companyId,
            ShopId = shopId,
            Username = username,
            FullName = username,
            RoleId = role == RoleConstants.SAdmin ? 1 : (role == RoleConstants.Admin ? 2 : 3)
        };
        var (token, _) = jwtService.GenerateAccessToken(user, role, Array.Empty<string>());
        return token;
    }

    [Fact]
    public async Task Scenario1_And_2_SAdmin_CannotCreateBill_Or_CollectPayment()
    {
        var client = _factory.CreateClient();
        var sadminToken = GenerateJwtForRole(1, "sadmin", RoleConstants.SAdmin, companyId: 1, shopId: 1);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sadminToken);

        // 1. SAdmin attempts to create a bill -> MUST BE DENIED (403 Forbidden)
        var billResp = await client.PostAsJsonAsync("/api/v1/billing/create", new CreateInvoiceDto(
            CustomerId: null,
            DeviceId: "POS-01",
            Items: new List<CreateInvoiceItemDto>(),
            DiscountAmount: 0,
            PaidAmount: 0,
            PaymentMode: PaymentMode.Cash));
        billResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // 2. SAdmin attempts payment collection -> MUST BE DENIED (403 Forbidden)
        var payResp = await client.PostAsJsonAsync("/api/v1/payments", new ProcessPaymentDto
        {
            InvoiceId = 1,
            PaymentMode = PaymentMode.Cash,
            Amount = 100
        });
        payResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // Also blocked from Orders and Sales Reports
        var orderResp = await client.GetAsync("/api/v1/orders");
        orderResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);

        var reportResp = await client.GetAsync("/api/v1/reports/summary");
        reportResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task Scenario5_And_6_Cashier_CannotCreateBranch_Or_ModifyBranchOrUser()
    {
        var client = _factory.CreateClient();
        var cashierToken = GenerateJwtForRole(10, "cashier1", RoleConstants.Cashier, companyId: 1, shopId: 1);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", cashierToken);

        // 5. Cashier attempts to create a Branch -> MUST BE DENIED (403 Forbidden)
        var createBranchResp = await client.PostAsJsonAsync("/api/v1/branches", new CreateBranchDto(
            ShopName: "Rogue Branch",
            AddressLine1: "Addr",
            AddressLine2: null,
            City: "Chennai",
            State: "TN",
            Pincode: "600001",
            Country: "India",
            ContactNumber: "9999999999",
            Email: "rogue@test.com",
            TimeZone: null,
            CurrencyCode: null,
            InvoiceHeader: null,
            InvoiceFooter: null));
        createBranchResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // 6. Cashier attempts to modify Branch or User ShopId -> MUST BE DENIED (403 Forbidden)
        var updateBranchResp = await client.PutAsJsonAsync("/api/v1/branches/1", new UpdateBranchDto(
            ShopName: "Hacked Branch",
            AddressLine1: "Addr",
            AddressLine2: null,
            City: "Chennai",
            State: "TN",
            Pincode: "600001",
            Country: "India",
            ContactNumber: "9999999999",
            Email: "hack@test.com",
            TimeZone: null,
            CurrencyCode: null,
            InvoiceHeader: null,
            InvoiceFooter: null));
        updateBranchResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);

        var updateUserResp = await client.PutAsJsonAsync("/api/v1/users/10", new UpdateUserDto(
            FullName: "Cashier 1",
            Email: null,
            MobileNumber: null,
            RoleId: 3,
            ShopId: 2));
        updateUserResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // Cashier cannot issue refunds
        var refundResp = await client.PostAsJsonAsync("/api/v1/payments/refund", new ProcessRefundDto
        {
            InvoiceId = 1,
            Amount = 10,
            Reason = "Test"
        });
        refundResp.StatusCode.Should().Be(HttpStatusCode.Forbidden);
    }

    [Fact]
    public async Task Scenario10_InactiveBranchUser_CannotLogin()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase($"BillingPOS_InactiveBranchTest_{Guid.NewGuid()}")
            .Options;

        await using var db = new BillingPOSDbContext(options);
        var hasher = new PasswordHasher();

        db.Roles.Add(new Role { Id = 3, Name = RoleConstants.Cashier, Description = "Cashier", IsActive = true });
        db.Companies.Add(new Company { Id = 1, AppId = 1, CompanyName = "Comp 1", Email = "c@t.com", MobileNumber = "9999999999", IsActive = true });
        db.Shops.Add(new Shop
        {
            Id = 5,
            AppId = 1,
            CompanyId = 1,
            ShopName = "Closed Branch",
            AddressLine1 = "Addr",
            City = "Chennai",
            State = "TN",
            Pincode = "600001",
            ContactNumber = "9999999999",
            Email = "b@t.com",
            IsActive = false // Inactive Branch
        });
        db.Users.Add(new User
        {
            Id = 50,
            AppId = 1,
            CompanyId = 1,
            ShopId = 5,
            FullName = "Branch Cashier",
            Username = "branch_cashier",
            PasswordHash = hasher.HashPassword("Pass@123!"),
            RoleId = 3,
            IsActive = true
        });
        await db.SaveChangesAsync();

        var jwtMock = new Mock<IJwtTokenService>();
        var authService = new AuthService(
            new GenericRepository<User>(_db(db)),
            new GenericRepository<Role, int>(_db(db)),
            new GenericRepository<RolePermission, int>(_db(db)),
            new GenericRepository<Permission, int>(_db(db)),
            new GenericRepository<RefreshToken>(_db(db)),
            new GenericRepository<UserSession>(_db(db)),
            new GenericRepository<LoginAuditLog>(_db(db)),
            new UnitOfWork(_db(db)),
            hasher,
            jwtMock.Object,
            new BillingPOS.Application.Validators.LoginRequestValidator(),
            new BillingPOS.Application.Validators.ChangePasswordValidator(),
            new BillingPOS.Application.Validators.ForgotPasswordValidator());

        var result = await authService.LoginAsync(new LoginRequestDto("branch_cashier", "Pass@123!"));
        result.Success.Should().BeFalse();
        result.Message.Should().Contain("inactive");
    }

    [Fact]
    public async Task Scenario7_HardwareConfiguration_And_TestPrint_AdminOnly()
    {
        var client = _factory.CreateClient();
        var sadminToken = GenerateJwtForRole(1, "sadmin", RoleConstants.SAdmin, companyId: 1, shopId: 1);
        var adminToken = GenerateJwtForRole(2, "admin", RoleConstants.Admin, companyId: 1, shopId: 1);
        var cashierToken = GenerateJwtForRole(10, "cashier1", RoleConstants.Cashier, companyId: 1, shopId: 1);

        var createDto = new CreatePrinterConfigurationDto(
            PrinterName: "Counter 58mm",
            ConnectionType: PrinterConnectionType.Bluetooth,
            IpAddress: null,
            Port: 9100,
            UsbDeviceName: null,
            BluetoothMacAddress: "66:32:35:57:B0:8D",
            PaperSize: PrinterPaperSize.Mm58,
            CharacterColumns: 32,
            AutoCutReceipt: true,
            OpenCashDrawer: false,
            PrintLogo: false,
            PrintQrCode: true,
            PrintCopies: 1,
            HeaderCustomText: null,
            FooterCustomText: null,
            IsDefault: true);

        // SAdmin denied write & test-print endpoints (403 Forbidden)
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", sadminToken);
        (await client.PostAsJsonAsync("/api/v1/hardware/printers", createDto)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.PostAsync("/api/v1/hardware/printers/1/set-default", null)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.PostAsync("/api/v1/hardware/test-print", null)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.DeleteAsync("/api/v1/hardware/printers/1")).StatusCode.Should().Be(HttpStatusCode.Forbidden);

        // Cashier denied write & test-print endpoints (403 Forbidden), allowed GET printers for customer billing
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", cashierToken);
        (await client.PostAsJsonAsync("/api/v1/hardware/printers", createDto)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.PostAsync("/api/v1/hardware/printers/1/set-default", null)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.PostAsync("/api/v1/hardware/test-print", null)).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.DeleteAsync("/api/v1/hardware/printers/1")).StatusCode.Should().Be(HttpStatusCode.Forbidden);
        (await client.GetAsync("/api/v1/hardware/printers")).StatusCode.Should().Be(HttpStatusCode.OK);

        // Admin allowed test-print and printer configuration
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", adminToken);
        (await client.PostAsync("/api/v1/hardware/test-print", null)).StatusCode.Should().NotBe(HttpStatusCode.Forbidden);
    }

    private static BillingPOSDbContext _db(BillingPOSDbContext db) => db;
}
