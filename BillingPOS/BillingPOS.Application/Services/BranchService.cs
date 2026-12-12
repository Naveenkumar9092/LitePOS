using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace BillingPOS.Application.Services;

public class BranchService : IBranchService
{
    private readonly IRepository<Shop> _shopRepository;
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<PosApplication> _appRepository;
    private readonly IRepository<ShopPreference> _preferenceRepository;
    private readonly IRepository<GstConfiguration> _gstConfigRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly ICurrentUserService _currentUserService;
    private readonly ISAdminMonitoringService? _monitoringService;

    public BranchService(
        IRepository<Shop> shopRepository,
        IRepository<Company> companyRepository,
        IRepository<PosApplication> appRepository,
        IRepository<ShopPreference> preferenceRepository,
        IRepository<GstConfiguration> gstConfigRepository,
        IUnitOfWork unitOfWork,
        ICurrentUserService currentUserService,
        ISAdminMonitoringService? monitoringService = null)
    {
        _shopRepository = shopRepository;
        _companyRepository = companyRepository;
        _appRepository = appRepository;
        _preferenceRepository = preferenceRepository;
        _gstConfigRepository = gstConfigRepository;
        _unitOfWork = unitOfWork;
        _currentUserService = currentUserService;
        _monitoringService = monitoringService;
    }

    public async Task<ApiResponse<List<BranchDto>>> GetBranchesAsync(long? companyId = null, CancellationToken cancellationToken = default)
    {
        var query = _shopRepository.Query().AsNoTracking();
        var role = _currentUserService.Role;

        if (role == RoleConstants.SAdmin)
        {
            if (companyId.HasValue)
            {
                query = query.Where(s => s.CompanyId == companyId.Value);
            }
        }
        else
        {
            if (_currentUserService.CompanyId.HasValue)
            {
                query = query.Where(s => s.CompanyId == _currentUserService.CompanyId.Value);
            }
            if (role == RoleConstants.Cashier && _currentUserService.ShopId.HasValue)
            {
                query = query.Where(s => s.Id == _currentUserService.ShopId.Value);
            }
        }

        var branches = await query
            .OrderByDescending(s => s.IsDefault)
            .ThenBy(s => s.ShopName)
            .ToListAsync(cancellationToken);

        return ApiResponse<List<BranchDto>>.Ok(branches.Select(MapToDto).ToList());
    }

    public async Task<ApiResponse<BranchDto>> GetBranchByIdAsync(long branchId, CancellationToken cancellationToken = default)
    {
        var branch = await _shopRepository.GetByIdAsync(branchId, cancellationToken);
        if (branch == null || !HasBranchAccess(branch))
        {
            return ApiResponse<BranchDto>.Fail("Branch not found.");
        }

        return ApiResponse<BranchDto>.Ok(MapToDto(branch));
    }

    public async Task<ApiResponse<BranchDto>> CreateBranchAsync(CreateBranchDto dto, CancellationToken cancellationToken = default)
    {
        if (_currentUserService.Role != RoleConstants.SAdmin)
        {
            return ApiResponse<BranchDto>.Fail("Multi-branch management is disabled. Each tenant manages one shop.");
        }

        long targetCompanyId;
        if (_currentUserService.Role == RoleConstants.SAdmin && dto.CompanyId.HasValue && dto.CompanyId.Value > 0)
        {
            targetCompanyId = dto.CompanyId.Value;
        }
        else if (_currentUserService.CompanyId.HasValue && _currentUserService.CompanyId.Value > 0)
        {
            targetCompanyId = _currentUserService.CompanyId.Value;
        }
        else
        {
            return ApiResponse<BranchDto>.Fail("Company context is required to create a branch.");
        }

        var existingShopExists = await _shopRepository.Query()
            .AnyAsync(s => s.CompanyId == targetCompanyId && s.IsActive, cancellationToken);
        if (existingShopExists)
        {
            return ApiResponse<BranchDto>.Fail("This tenant already has an active shop. Each tenant is limited to one shop.");
        }

        var company = await _companyRepository.GetByIdAsync(targetCompanyId, cancellationToken);
        if (company == null || !company.IsActive)
        {
            return ApiResponse<BranchDto>.Fail("Target company not found or inactive.");
        }

        if (string.IsNullOrWhiteSpace(dto.ShopName))
        {
            return ApiResponse<BranchDto>.Fail("Branch name is required.");
        }

        var duplicate = await _shopRepository.Query()
            .AnyAsync(s => s.CompanyId == targetCompanyId && s.ShopName.ToLower() == dto.ShopName.Trim().ToLower() && s.IsActive, cancellationToken);
        if (duplicate)
        {
            return ApiResponse<BranchDto>.Fail($"A branch named '{dto.ShopName}' already exists for this company.");
        }

        var app = await _appRepository.GetByIdAsync(company.AppId, cancellationToken);

        var branch = new Shop
        {
            AppId = company.AppId,
            CompanyId = company.Id,
            ShopName = dto.ShopName.Trim(),
            AddressLine1 = dto.AddressLine1.Trim(),
            AddressLine2 = dto.AddressLine2?.Trim(),
            City = dto.City.Trim(),
            State = dto.State.Trim(),
            Pincode = dto.Pincode.Trim(),
            Country = string.IsNullOrWhiteSpace(dto.Country) ? "India" : dto.Country.Trim(),
            ContactNumber = dto.ContactNumber.Trim(),
            Email = dto.Email.Trim().ToLowerInvariant(),
            TimeZone = !string.IsNullOrWhiteSpace(dto.TimeZone) ? dto.TimeZone.Trim() : (app?.DefaultTimeZone ?? "India Standard Time"),
            CurrencyCode = !string.IsNullOrWhiteSpace(dto.CurrencyCode) ? dto.CurrencyCode.Trim().ToUpperInvariant() : (app?.DefaultCurrencyCode ?? "INR"),
            InvoiceHeader = dto.InvoiceHeader?.Trim(),
            InvoiceFooter = dto.InvoiceFooter?.Trim(),
            IsDefault = dto.IsDefault,
            IsActive = true,
            CreatedAtUtc = DateTime.UtcNow
        };

        await _shopRepository.AddAsync(branch, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "BranchCreated",
                "Branch",
                branch.Id.ToString(),
                branch.CompanyId,
                branch.Id,
                null,
                $"ShopName={branch.ShopName}, City={branch.City}, IsActive={branch.IsActive}",
                cancellationToken);
        }

        return ApiResponse<BranchDto>.Ok(MapToDto(branch), "Branch created successfully.");
    }

    public async Task<ApiResponse<BranchDto>> UpdateBranchAsync(long branchId, UpdateBranchDto dto, CancellationToken cancellationToken = default)
    {
        var branch = await _shopRepository.GetByIdAsync(branchId, cancellationToken);
        if (branch == null || !HasBranchAccess(branch))
        {
            return ApiResponse<BranchDto>.Fail("Branch not found.");
        }

        branch.ShopName = dto.ShopName.Trim();
        branch.AddressLine1 = dto.AddressLine1.Trim();
        branch.AddressLine2 = dto.AddressLine2?.Trim();
        branch.City = dto.City.Trim();
        branch.State = dto.State.Trim();
        branch.Pincode = dto.Pincode.Trim();
        if (!string.IsNullOrWhiteSpace(dto.Country)) branch.Country = dto.Country.Trim();
        branch.ContactNumber = dto.ContactNumber.Trim();
        branch.Email = dto.Email.Trim().ToLowerInvariant();
        if (!string.IsNullOrWhiteSpace(dto.TimeZone)) branch.TimeZone = dto.TimeZone.Trim();
        if (!string.IsNullOrWhiteSpace(dto.CurrencyCode)) branch.CurrencyCode = dto.CurrencyCode.Trim().ToUpperInvariant();
        branch.InvoiceHeader = dto.InvoiceHeader?.Trim();
        branch.InvoiceFooter = dto.InvoiceFooter?.Trim();
        branch.IsDefault = dto.IsDefault;
        branch.IsActive = dto.IsActive;
        branch.UpdatedAtUtc = DateTime.UtcNow;

        _shopRepository.Update(branch);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return ApiResponse<BranchDto>.Ok(MapToDto(branch), "Branch updated successfully.");
    }

    /// <summary>
    /// Resolves configuration using strict inheritance:
    /// Branch Configuration -> Company Configuration -> Application Default Configuration.
    /// </summary>
    public async Task<ApiResponse<EffectiveConfigurationDto>> GetEffectiveConfigurationAsync(long? branchId = null, CancellationToken cancellationToken = default)
    {
        long targetBranchId = (_currentUserService.Role == RoleConstants.Cashier && _currentUserService.ShopId.HasValue)
            ? _currentUserService.ShopId.Value
            : (branchId ?? _currentUserService.ShopId ?? 0);

        Shop? branch = null;
        if (targetBranchId > 0)
        {
            branch = await _shopRepository.GetByIdAsync(targetBranchId, cancellationToken);
        }
        else if (_currentUserService.CompanyId.HasValue)
        {
            branch = await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == _currentUserService.CompanyId.Value && s.IsActive, cancellationToken);
        }

        if (branch == null || !HasBranchAccess(branch))
        {
            return ApiResponse<EffectiveConfigurationDto>.Fail("Branch not found.");
        }

        var company = await _companyRepository.GetByIdAsync(branch.CompanyId, cancellationToken);
        var app = await _appRepository.GetByIdAsync(branch.AppId, cancellationToken)
            ?? await _appRepository.FirstOrDefaultAsync(a => a.IsActive, cancellationToken);

        var branchPref = await _preferenceRepository.FirstOrDefaultAsync(p => p.ShopId == branch.Id, cancellationToken);
        var gstConfig = await _gstConfigRepository.FirstOrDefaultAsync(g => g.ShopId == branch.Id && !g.IsDeleted, cancellationToken)
            ?? await _gstConfigRepository.FirstOrDefaultAsync(g => g.CompanyId == branch.CompanyId && !g.IsDeleted, cancellationToken);

        // 1. Currency inheritance: Branch -> Application Default
        string currency;
        string currencySource;
        if (!string.IsNullOrWhiteSpace(branch.CurrencyCode))
        {
            currency = branch.CurrencyCode;
            currencySource = "Branch";
        }
        else
        {
            currency = app?.DefaultCurrencyCode ?? "INR";
            currencySource = "Application";
        }

        // 2. TimeZone inheritance: Branch -> Application Default
        string timeZone;
        string timeZoneSource;
        if (!string.IsNullOrWhiteSpace(branch.TimeZone))
        {
            timeZone = branch.TimeZone;
            timeZoneSource = "Branch";
        }
        else
        {
            timeZone = app?.DefaultTimeZone ?? "India Standard Time";
            timeZoneSource = "Application";
        }

        // 3. GST Rate inheritance: BranchPreference -> Application Default
        decimal gstRate;
        string gstRateSource;
        if (branchPref != null && branchPref.DefaultGstRate > 0)
        {
            gstRate = branchPref.DefaultGstRate;
            gstRateSource = "Branch";
        }
        else
        {
            gstRate = app?.DefaultGstRate ?? 5.0m;
            gstRateSource = "Application";
        }

        // 4. Invoice Header & Footer inheritance: Branch -> BranchPreference -> Company GstConfiguration
        var header = !string.IsNullOrWhiteSpace(branch.InvoiceHeader)
            ? branch.InvoiceHeader
            : (!string.IsNullOrWhiteSpace(branchPref?.ReceiptHeaderCustom) ? branchPref.ReceiptHeaderCustom : gstConfig?.InvoiceHeader);

        var footer = !string.IsNullOrWhiteSpace(branch.InvoiceFooter)
            ? branch.InvoiceFooter
            : (!string.IsNullOrWhiteSpace(branchPref?.ReceiptFooterCustom) ? branchPref.ReceiptFooterCustom : gstConfig?.InvoiceFooter);

        var effective = new EffectiveConfigurationDto(
            AppId: app?.Id ?? branch.AppId,
            CompanyId: company?.Id ?? branch.CompanyId,
            BranchId: branch.Id,
            BranchName: branch.ShopName,
            CurrencyCode: currency,
            TimeZone: timeZone,
            DefaultGstRate: gstRate,
            InvoiceHeader: header,
            InvoiceFooter: footer,
            CurrencySource: currencySource,
            TimeZoneSource: timeZoneSource,
            GstRateSource: gstRateSource
        );

        return ApiResponse<EffectiveConfigurationDto>.Ok(effective);
    }

    private bool HasBranchAccess(Shop branch)
    {
        if (_currentUserService.Role == RoleConstants.SAdmin) return true;
        if (_currentUserService.CompanyId.HasValue && branch.CompanyId != _currentUserService.CompanyId.Value) return false;
        if (_currentUserService.Role == RoleConstants.Cashier && _currentUserService.ShopId.HasValue && branch.Id != _currentUserService.ShopId.Value) return false;
        return true;
    }

    private static BranchDto MapToDto(Shop s) => new(
        s.Id,
        s.AppId,
        s.CompanyId,
        s.ShopName,
        s.AddressLine1,
        s.AddressLine2,
        s.City,
        s.State,
        s.Pincode,
        s.Country,
        s.ContactNumber,
        s.Email,
        s.TimeZone,
        s.CurrencyCode,
        s.InvoiceHeader,
        s.InvoiceFooter,
        s.IsDefault,
        s.IsActive,
        s.CreatedAtUtc
    );
}
