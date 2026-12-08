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

public class BranchAndTenantIsolationTests : IDisposable
{
    private readonly BillingPOSDbContext _dbContext;

    public BranchAndTenantIsolationTests()
    {
        var options = new DbContextOptionsBuilder<BillingPOSDbContext>()
            .UseInMemoryDatabase(databaseName: $"BillingPOS_BranchTest_{Guid.NewGuid()}")
            .Options;

        _dbContext = new BillingPOSDbContext(options);
        SeedMultiTenantData();
    }

    private void SeedMultiTenantData()
    {
        var app = new PosApplication
        {
            Id = 1,
            AppName = "LitePOS",
            AppCode = "LITEPOS",
            DefaultCurrencyCode = "INR",
            DefaultTimeZone = "India Standard Time",
            DefaultGstRate = 5.0m,
            IsActive = true
        };

        var comp1 = new Company
        {
            Id = 1,
            AppId = 1,
            CompanyName = "Company A",
            Email = "a@test.com",
            MobileNumber = "9999999991",
            IsActive = true
        };

        var comp2 = new Company
        {
            Id = 2,
            AppId = 1,
            CompanyName = "Company B",
            Email = "b@test.com",
            MobileNumber = "9999999992",
            IsActive = true
        };

        var branch1A = new Shop
        {
            Id = 1,
            AppId = 1,
            CompanyId = 1,
            ShopName = "Company A - Branch 1",
            AddressLine1 = "Addr 1",
            City = "Chennai",
            State = "TN",
            Pincode = "600001",
            ContactNumber = "9999999991",
            Email = "b1@test.com",
            CurrencyCode = "INR",
            TimeZone = "Asia/Kolkata",
            IsDefault = true,
            IsActive = true
        };

        var branch1B = new Shop
        {
            Id = 2,
            AppId = 1,
            CompanyId = 1,
            ShopName = "Company A - Branch 2",
            AddressLine1 = "Addr 2",
            City = "Madurai",
            State = "TN",
            Pincode = "625001",
            ContactNumber = "9999999993",
            Email = "b2@test.com",
            CurrencyCode = "", // Empty -> inherits Application DefaultCurrencyCode
            TimeZone = "",     // Empty -> inherits Application DefaultTimeZone
            IsDefault = false,
            IsActive = true
        };

        var branch2A = new Shop
        {
            Id = 3,
            AppId = 1,
            CompanyId = 2,
            ShopName = "Company B - Branch 1",
            AddressLine1 = "Addr 3",
            City = "Coimbatore",
            State = "TN",
            Pincode = "641001",
            ContactNumber = "9999999994",
            Email = "b3@test.com",
            IsDefault = true,
            IsActive = true
        };

        _dbContext.Applications.Add(app);
        _dbContext.Companies.AddRange(comp1, comp2);
        _dbContext.Shops.AddRange(branch1A, branch1B, branch2A);
        _dbContext.SaveChanges();
    }

    private BranchService CreateBranchService(string role, long? companyId, long? shopId)
    {
        var currentUser = new Mock<ICurrentUserService>();
        currentUser.Setup(s => s.Role).Returns(role);
        currentUser.Setup(s => s.CompanyId).Returns(companyId);
        currentUser.Setup(s => s.ShopId).Returns(shopId);
        currentUser.Setup(s => s.AppId).Returns(1);

        return new BranchService(
            new GenericRepository<Shop>(_dbContext),
            new GenericRepository<Company>(_dbContext),
            new GenericRepository<PosApplication>(_dbContext),
            new GenericRepository<ShopPreference>(_dbContext),
            new GenericRepository<GstConfiguration>(_dbContext),
            new UnitOfWork(_dbContext),
            currentUser.Object);
    }

    [Fact]
    public async Task Admin_CanCreateAndListMultipleBranches_ForOwnCompanyOnly()
    {
        var service = CreateBranchService(RoleConstants.Admin, companyId: 1, shopId: 1);

        var createResult = await service.CreateBranchAsync(new CreateBranchDto(
            ShopName: "Company A - Branch 3",
            AddressLine1: "Addr 4",
            AddressLine2: null,
            City: "Trichy",
            State: "TN",
            Pincode: "620001",
            Country: "India",
            ContactNumber: "9888888888",
            Email: "b3a@test.com",
            TimeZone: null,
            CurrencyCode: null,
            InvoiceHeader: null,
            InvoiceFooter: null));

        createResult.Success.Should().BeTrue();
        createResult.Data!.CompanyId.Should().Be(1);

        var listResult = await service.GetBranchesAsync();
        listResult.Success.Should().BeTrue();
        listResult.Data!.Should().HaveCount(3);
        listResult.Data.All(b => b.CompanyId == 1).Should().BeTrue();
    }

    [Fact]
    public async Task Admin_CannotAccessAnotherCompanyBranch()
    {
        var service = CreateBranchService(RoleConstants.Admin, companyId: 1, shopId: 1);
        var result = await service.GetBranchByIdAsync(3); // Branch 3 belongs to Company 2

        result.Success.Should().BeFalse();
    }

    [Fact]
    public async Task Cashier_CanOnlyViewAssignedBranch()
    {
        var service = CreateBranchService(RoleConstants.Cashier, companyId: 1, shopId: 1);

        var listResult = await service.GetBranchesAsync();
        listResult.Success.Should().BeTrue();
        listResult.Data!.Should().ContainSingle(b => b.Id == 1);

        var otherBranchResult = await service.GetBranchByIdAsync(2);
        otherBranchResult.Success.Should().BeFalse();
    }

    [Fact]
    public async Task EffectiveConfiguration_InheritsFromApplicationDefaults_WhenBranchValuesEmpty()
    {
        var service = CreateBranchService(RoleConstants.Admin, companyId: 1, shopId: 2);
        var result = await service.GetEffectiveConfigurationAsync(2);

        result.Success.Should().BeTrue();
        result.Data!.CurrencyCode.Should().Be("INR");
        result.Data.CurrencySource.Should().Be("Application");
        result.Data.TimeZone.Should().Be("India Standard Time");
        result.Data.TimeZoneSource.Should().Be("Application");
        result.Data.DefaultGstRate.Should().Be(5.0m);
        result.Data.GstRateSource.Should().Be("Application");
    }

    public void Dispose()
    {
        _dbContext.Dispose();
    }
}
