using BillingPOS.Application.DTOs;
using BillingPOS.Application.Exceptions;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using FluentValidation;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using ValidationException = BillingPOS.Application.Exceptions.ValidationException;

namespace BillingPOS.Application.Services;

public class CompanyService : ICompanyService
{
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<Shop> _shopRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly ICurrentUserService _currentUserService;
    private readonly IValidator<CompanySetupRequestDto> _setupValidator;
    private readonly IValidator<UpdateCompanyProfileDto> _profileValidator;
    private readonly IValidator<UpdateShopConfigurationDto> _shopConfigValidator;
    private readonly IMemoryCache? _cache;
    private readonly IRepository<Invoice>? _invoiceRepository;
    private readonly IRepository<Customer>? _customerRepository;
    private readonly IRepository<Product>? _productRepository;
    private readonly ISubscriptionService? _subscriptionService;

    private string GetProfileCacheKey(long companyId) => $"company_profile_{companyId}";
    private string GetShopConfigCacheKey(long companyId, long? shopId) => $"shop_configuration_{companyId}_{shopId ?? 0}";

    private void InvalidateCompanyCache(long? companyId = null, long? shopId = null)
    {
        var cid = companyId ?? _currentUserService.CompanyId ?? 1;
        var sid = shopId ?? _currentUserService.ShopId;
        _cache?.Remove(GetProfileCacheKey(cid));
        _cache?.Remove(GetShopConfigCacheKey(cid, sid));
        _cache?.Remove(GetShopConfigCacheKey(cid, null));
        _cache?.Remove($"tenant_status_{cid}");
    }

    private async Task<Company?> ResolveTargetCompanyAsync(CancellationToken cancellationToken)
    {
        if (_currentUserService.CompanyId.HasValue && _currentUserService.CompanyId.Value > 0)
        {
            return await _companyRepository.GetByIdAsync(_currentUserService.CompanyId.Value, cancellationToken);
        }

        if (!_currentUserService.IsAuthenticated ||
            string.Equals(_currentUserService.Role, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase))
        {
            return await _companyRepository.Query()
                .Where(c => c.IsActive)
                .OrderBy(c => c.Id)
                .FirstOrDefaultAsync(cancellationToken);
        }

        throw new UnauthorizedAccessException("Authenticated tenant context is required.");
    }

    public CompanyService(
        IRepository<Company> companyRepository,
        IRepository<Shop> shopRepository,
        IUnitOfWork unitOfWork,
        ICurrentUserService currentUserService,
        IValidator<CompanySetupRequestDto> setupValidator,
        IValidator<UpdateCompanyProfileDto> profileValidator,
        IValidator<UpdateShopConfigurationDto> shopConfigValidator,
        IMemoryCache? cache = null,
        IRepository<Invoice>? invoiceRepository = null,
        IRepository<Customer>? customerRepository = null,
        IRepository<Product>? productRepository = null,
        ISubscriptionService? subscriptionService = null)
    {
        _companyRepository = companyRepository;
        _shopRepository = shopRepository;
        _unitOfWork = unitOfWork;
        _currentUserService = currentUserService;
        _setupValidator = setupValidator;
        _profileValidator = profileValidator;
        _shopConfigValidator = shopConfigValidator;
        _cache = cache;
        _invoiceRepository = invoiceRepository;
        _customerRepository = customerRepository;
        _productRepository = productRepository;
        _subscriptionService = subscriptionService;
    }

    public async Task<CompanyProfileDto> SetupCompanyAsync(CompanySetupRequestDto request, CancellationToken cancellationToken = default)
    {
        var validationResult = await _setupValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var normalizedName = request.CompanyName.Trim();
        var duplicateCompany = await _companyRepository.FirstOrDefaultAsync(
            c => c.CompanyName.ToLower() == normalizedName.ToLower(),
            cancellationToken);
        if (duplicateCompany != null)
        {
            throw new AppException($"A company named '{normalizedName}' already exists.");
        }

        var company = new Company
        {
            CompanyName = request.CompanyName.Trim(),
            LegalName = request.LegalName?.Trim(),
            BusinessType = request.BusinessType,
            GSTIN = request.GSTIN?.Trim().ToUpperInvariant(),
            PAN = request.PAN?.Trim().ToUpperInvariant(),
            Email = request.Email.Trim().ToLowerInvariant(),
            MobileNumber = request.MobileNumber.Trim(),
            Website = request.Website?.Trim(),
            IsActive = true
        };

        var shop = new Shop
        {
            AppId = _currentUserService.AppId ?? 1,
            ShopName = request.ShopName.Trim(),
            IsDefault = true,
            AddressLine1 = request.AddressLine1.Trim(),
            AddressLine2 = request.AddressLine2?.Trim(),
            City = request.City.Trim(),
            State = request.State.Trim(),
            Pincode = request.Pincode.Trim(),
            Country = string.IsNullOrWhiteSpace(request.Country) ? "India" : request.Country.Trim(),
            ContactNumber = request.ContactNumber.Trim(),
            Email = request.ShopEmail.Trim().ToLowerInvariant(),
            TimeZone = string.IsNullOrWhiteSpace(request.TimeZone) ? "India Standard Time" : request.TimeZone.Trim(),
            CurrencyCode = string.IsNullOrWhiteSpace(request.CurrencyCode) ? "INR" : request.CurrencyCode.Trim().ToUpperInvariant(),
            InvoiceHeader = request.InvoiceHeader?.Trim(),
            InvoiceFooter = request.InvoiceFooter?.Trim(),
            IsActive = true,
            Company = company
        };

        company.AppId = _currentUserService.AppId ?? 1;
        company.Shops.Add(shop);

        await _companyRepository.AddAsync(company, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);
        InvalidateCompanyCache(company.Id, shop.Id);

        return MapToProfileDto(company, shop);
    }

    public async Task<List<CompanyProfileDto>> GetAllCompaniesAsync(CancellationToken cancellationToken = default)
    {
        var companies = await _companyRepository.Query()
            .Include(c => c.Shops)
            .OrderByDescending(c => c.CreatedAtUtc)
            .ToListAsync(cancellationToken);

        return companies.Select(c =>
        {
            var defaultShop = c.Shops.FirstOrDefault(s => s.IsDefault) ?? c.Shops.FirstOrDefault();
            return MapToProfileDto(c, defaultShop);
        }).ToList();
    }

    public async Task<bool> UpdateCompanyStatusAsync(long companyId, bool isActive, CancellationToken cancellationToken = default)
    {
        var company = await _companyRepository.GetByIdAsync(companyId, cancellationToken)
            ?? throw new NotFoundException($"Company with ID {companyId} was not found.");

        company.IsActive = isActive;
        company.TenantStatus = isActive ? TenantStatus.Active : TenantStatus.Suspended;
        company.UpdatedAtUtc = DateTime.UtcNow;
        _companyRepository.Update(company);
        await _unitOfWork.SaveChangesAsync(cancellationToken);
        InvalidateCompanyCache(company.Id, null);
        return true;
    }

    public async Task<CompanyProfileDto> GetCompanyProfileAsync(CancellationToken cancellationToken = default)
    {
        if (_currentUserService.CompanyId.HasValue && _currentUserService.CompanyId.Value > 0)
        {
            var cid = _currentUserService.CompanyId.Value;
            var cacheKey = GetProfileCacheKey(cid);
            if (_cache != null && _cache.TryGetValue(cacheKey, out CompanyProfileDto? cachedProfile) && cachedProfile != null)
            {
                return cachedProfile;
            }
        }

        var company = await ResolveTargetCompanyAsync(cancellationToken);
        if (company == null)
        {
            throw new NotFoundException("Company profile not found. Please complete company setup first.");
        }

        var shop = _currentUserService.ShopId.HasValue
            ? await _shopRepository.FirstOrDefaultAsync(s => s.Id == _currentUserService.ShopId.Value && s.CompanyId == company.Id && s.IsActive, cancellationToken)
            : null;
        shop ??= await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == company.Id && s.IsActive, cancellationToken);

        var result = MapToProfileDto(company, shop);

        if (_cache != null)
        {
            _cache.Set(GetProfileCacheKey(company.Id), result, new MemoryCacheEntryOptions
            {
                SlidingExpiration = TimeSpan.FromMinutes(30),
                AbsoluteExpirationRelativeToNow = TimeSpan.FromHours(2)
            });
        }

        return result;
    }

    public async Task<CompanyProfileDto> UpdateCompanyProfileAsync(UpdateCompanyProfileDto request, CancellationToken cancellationToken = default)
    {
        var validationResult = await _profileValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var company = await ResolveTargetCompanyAsync(cancellationToken);
        if (company == null)
        {
            throw new NotFoundException("Company profile not found.");
        }

        company.CompanyName = request.CompanyName.Trim();
        company.LegalName = request.LegalName?.Trim();
        company.BusinessType = request.BusinessType;
        company.GSTIN = request.GSTIN?.Trim().ToUpperInvariant();
        company.PAN = request.PAN?.Trim().ToUpperInvariant();
        company.Email = request.Email.Trim().ToLowerInvariant();
        company.MobileNumber = request.MobileNumber.Trim();
        company.Website = request.Website?.Trim();
        if (!string.IsNullOrWhiteSpace(request.LogoStorageKey))
        {
            company.LogoStorageKey = request.LogoStorageKey.Trim();
        }

        _companyRepository.Update(company);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var shop = _currentUserService.ShopId.HasValue
            ? await _shopRepository.FirstOrDefaultAsync(s => s.Id == _currentUserService.ShopId.Value && s.CompanyId == company.Id && s.IsActive, cancellationToken)
            : null;
        shop ??= await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == company.Id && s.IsActive, cancellationToken);

        InvalidateCompanyCache(company.Id, shop?.Id);
        return MapToProfileDto(company, shop);
    }

    public async Task<ShopConfigurationDto> GetShopConfigurationAsync(CancellationToken cancellationToken = default)
    {
        if (_currentUserService.CompanyId.HasValue && _currentUserService.CompanyId.Value > 0)
        {
            var cid = _currentUserService.CompanyId.Value;
            var cacheKey = GetShopConfigCacheKey(cid, _currentUserService.ShopId);
            if (_cache != null && _cache.TryGetValue(cacheKey, out ShopConfigurationDto? cachedConfig) && cachedConfig != null)
            {
                return cachedConfig;
            }
        }

        var company = await ResolveTargetCompanyAsync(cancellationToken);
        if (company == null)
        {
            throw new NotFoundException("Company profile not found.");
        }

        var shop = _currentUserService.ShopId.HasValue
            ? await _shopRepository.FirstOrDefaultAsync(s => s.Id == _currentUserService.ShopId.Value && s.CompanyId == company.Id && s.IsActive, cancellationToken)
            : null;
        shop ??= await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == company.Id && s.IsActive, cancellationToken);
        if (shop == null)
        {
            throw new NotFoundException("Shop details not found.");
        }

        var result = MapToShopConfigurationDto(company, shop);
        if (_cache != null)
        {
            _cache.Set(GetShopConfigCacheKey(company.Id, _currentUserService.ShopId), result, new MemoryCacheEntryOptions
            {
                SlidingExpiration = TimeSpan.FromMinutes(30),
                AbsoluteExpirationRelativeToNow = TimeSpan.FromHours(2)
            });
        }

        return result;
    }

    public async Task<ShopConfigurationDto> UpdateShopConfigurationAsync(UpdateShopConfigurationDto request, CancellationToken cancellationToken = default)
    {
        var validationResult = await _shopConfigValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var company = await ResolveTargetCompanyAsync(cancellationToken);
        if (company == null)
        {
            throw new NotFoundException("Company profile not found.");
        }

        var shop = _currentUserService.ShopId.HasValue
            ? await _shopRepository.FirstOrDefaultAsync(s => s.Id == _currentUserService.ShopId.Value && s.CompanyId == company.Id && s.IsActive, cancellationToken)
            : null;
        shop ??= await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == company.Id && s.IsActive, cancellationToken);
        if (shop == null)
        {
            throw new NotFoundException("Shop details not found.");
        }

        // Update company business type if modified in shop configuration
        company.BusinessType = request.BusinessType;
        _companyRepository.Update(company);

        // Update shop properties
        shop.ShopName = request.ShopName.Trim();
        shop.AddressLine1 = request.AddressLine1.Trim();
        shop.AddressLine2 = request.AddressLine2?.Trim();
        shop.City = request.City.Trim();
        shop.State = request.State.Trim();
        shop.Pincode = request.Pincode.Trim();
        shop.ContactNumber = request.ContactNumber.Trim();
        shop.Email = request.Email.Trim().ToLowerInvariant();
        shop.TimeZone = string.IsNullOrWhiteSpace(request.TimeZone) ? "India Standard Time" : request.TimeZone.Trim();
        shop.CurrencyCode = string.IsNullOrWhiteSpace(request.CurrencyCode) ? "INR" : request.CurrencyCode.Trim().ToUpperInvariant();
        shop.InvoiceHeader = request.InvoiceHeader?.Trim();
        shop.InvoiceFooter = request.InvoiceFooter?.Trim();

        _shopRepository.Update(shop);
        await _unitOfWork.SaveChangesAsync(cancellationToken);
        InvalidateCompanyCache(company.Id, shop.Id);

        return MapToShopConfigurationDto(company, shop);
    }

    public async Task<string> UploadLogoAsync(Stream fileStream, string fileName, string contentType, CancellationToken cancellationToken = default)
    {
        var company = await ResolveTargetCompanyAsync(cancellationToken);
        if (company == null)
        {
            throw new NotFoundException("Company profile not found. Please setup company first.");
        }

        var allowedExtensions = new[] { ".png", ".jpg", ".jpeg", ".webp", ".svg" };
        var ext = Path.GetExtension(fileName).ToLowerInvariant();
        if (!allowedExtensions.Contains(ext))
        {
            throw new AppException("Invalid image file format. Allowed formats: PNG, JPG, JPEG, WEBP, SVG.");
        }

        try
        {
            using var httpClient = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
            using var content = new MultipartFormDataContent();
            using var memoryStream = new MemoryStream();
            await fileStream.CopyToAsync(memoryStream, cancellationToken);
            var fileBytes = memoryStream.ToArray();
            var streamContent = new ByteArrayContent(fileBytes);
            if (!string.IsNullOrEmpty(contentType))
            {
                streamContent.Headers.ContentType = new System.Net.Http.Headers.MediaTypeHeaderValue(contentType);
            }
            content.Add(streamContent, "file", fileName);

            var response = await httpClient.PostAsync("https://api.pozo.dev/pozo-common-image-api/upload", content, cancellationToken);
            if (response.IsSuccessStatusCode)
            {
                var responseBody = await response.Content.ReadAsStringAsync(cancellationToken);
                using var doc = System.Text.Json.JsonDocument.Parse(responseBody);
                if (doc.RootElement.TryGetProperty("status", out var statusProp) && statusProp.GetBoolean() &&
                    doc.RootElement.TryGetProperty("image", out var imageProp))
                {
                    var pozoUrl = imageProp.GetString();
                    if (!string.IsNullOrWhiteSpace(pozoUrl))
                    {
                        company.LogoStorageKey = pozoUrl;
                        _companyRepository.Update(company);
                        await _unitOfWork.SaveChangesAsync(cancellationToken);
                        InvalidateCompanyCache();
                        return pozoUrl;
                    }
                }
            }
            if (fileStream.CanSeek) fileStream.Position = 0;
        }
        catch
        {
            if (fileStream.CanSeek) fileStream.Position = 0;
        }

        var uploadDir = Path.Combine(Directory.GetCurrentDirectory(), "uploads", "company");
        if (!Directory.Exists(uploadDir))
        {
            Directory.CreateDirectory(uploadDir);
        }

        var storageKey = $"logo_{Guid.NewGuid()}{ext}";
        var filePath = Path.Combine(uploadDir, storageKey);

        using (var outputStream = new FileStream(filePath, FileMode.Create))
        {
            await fileStream.CopyToAsync(outputStream, cancellationToken);
        }

        company.LogoStorageKey = storageKey;
        _companyRepository.Update(company);
        await _unitOfWork.SaveChangesAsync(cancellationToken);
        InvalidateCompanyCache();

        return storageKey;
    }

    public async Task<TenantDataExportDto> ExportTenantDataAsync(CancellationToken cancellationToken = default)
    {
        var profile = await GetCompanyProfileAsync(cancellationToken);
        var cid = profile.CompanyId;

        var invoicesCount = _invoiceRepository != null
            ? await _invoiceRepository.Query().AsNoTracking().CountAsync(i => i.CompanyId == cid, cancellationToken)
            : 0;
        var customersCount = _customerRepository != null
            ? await _customerRepository.Query().AsNoTracking().CountAsync(c => c.CompanyId == cid && c.IsActive, cancellationToken)
            : 0;
        var productsCount = _productRepository != null
            ? await _productRepository.Query().AsNoTracking().CountAsync(p => p.CompanyId == cid && p.IsActive, cancellationToken)
            : 0;

        TenantSubscriptionDto? activeSub = null;
        List<SubscriptionInvoiceDto> subInvoices = new();
        if (_subscriptionService != null)
        {
            var subRes = await _subscriptionService.GetTenantSubscriptionByCompanyIdAsync(cid, cancellationToken);
            if (subRes.Success) activeSub = subRes.Data;
            var invRes = await _subscriptionService.GetTenantSubscriptionInvoicesAsync(cid, cancellationToken);
            if (invRes.Success && invRes.Data != null) subInvoices = invRes.Data;
        }

        return new TenantDataExportDto(
            ExportedAtUtc: DateTime.UtcNow,
            CompanyProfile: profile,
            ActiveSubscription: activeSub,
            TotalInvoicesCount: invoicesCount,
            TotalCustomersCount: customersCount,
            TotalProductsCount: productsCount,
            SubscriptionInvoices: subInvoices);
    }

    private static CompanyProfileDto MapToProfileDto(Company company, Shop? shop)
    {
        return new CompanyProfileDto
        {
            CompanyId = company.Id,
            CompanyName = company.CompanyName,
            LegalName = company.LegalName,
            BusinessType = company.BusinessType,
            GSTIN = company.GSTIN,
            PAN = company.PAN,
            Email = company.Email,
            MobileNumber = company.MobileNumber,
            Website = company.Website,
            LogoStorageKey = company.LogoStorageKey,
            IsActive = company.IsActive,
            CreatedAtUtc = company.CreatedAtUtc,
            UpdatedAtUtc = company.UpdatedAtUtc,
            Shop = shop == null ? null : new ShopDto
            {
                ShopId = shop.Id,
                CompanyId = shop.CompanyId,
                ShopName = shop.ShopName,
                AddressLine1 = shop.AddressLine1,
                AddressLine2 = shop.AddressLine2,
                City = shop.City,
                State = shop.State,
                Pincode = shop.Pincode,
                Country = shop.Country,
                ContactNumber = shop.ContactNumber,
                Email = shop.Email,
                TimeZone = shop.TimeZone,
                CurrencyCode = shop.CurrencyCode,
                InvoiceHeader = shop.InvoiceHeader,
                InvoiceFooter = shop.InvoiceFooter,
                IsActive = shop.IsActive
            }
        };
    }

    private static ShopConfigurationDto MapToShopConfigurationDto(Company company, Shop shop)
    {
        return new ShopConfigurationDto
        {
            ShopId = shop.Id,
            ShopName = shop.ShopName,
            BusinessType = company.BusinessType,
            TimeZone = shop.TimeZone,
            CurrencyCode = shop.CurrencyCode,
            InvoiceHeader = shop.InvoiceHeader,
            InvoiceFooter = shop.InvoiceFooter,
            AddressLine1 = shop.AddressLine1,
            AddressLine2 = shop.AddressLine2,
            City = shop.City,
            State = shop.State,
            Pincode = shop.Pincode,
            ContactNumber = shop.ContactNumber,
            Email = shop.Email
        };
    }
}
