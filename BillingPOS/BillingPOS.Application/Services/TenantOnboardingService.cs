using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Distributed;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;

namespace BillingPOS.Application.Services;

public class TenantOnboardingService : ITenantOnboardingService
{
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<Shop> _shopRepository;
    private readonly IRepository<User> _userRepository;
    private readonly IRepository<Role, int> _roleRepository;
    private readonly IRepository<RolePermission, int> _rolePermissionRepository;
    private readonly IRepository<GstConfiguration> _gstConfigRepository;
    private readonly IRepository<ShopPreference> _preferenceRepository;
    private readonly IRepository<Product> _productRepository;
    private readonly IRepository<PrinterConfiguration> _printerRepository;
    private readonly IRepository<Invoice> _invoiceRepository;
    private readonly IRepository<RefreshToken> _refreshTokenRepository;
    private readonly ISubscriptionService _subscriptionService;
    private readonly IPasswordHasher _passwordHasher;
    private readonly IJwtTokenService _jwtTokenService;
    private readonly ICurrentUserService _currentUserService;
    private readonly IDateTimeService _dateTimeService;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IMemoryCache _cache;
    private readonly ILogger<TenantOnboardingService> _logger;
    private readonly ISAdminMonitoringService? _monitoringService;
    private readonly IDistributedCache? _distributedCache;
    private readonly IAppEnvironment? _appEnvironment;
    private readonly IPlatformConfigService? _platformConfigService;

    public TenantOnboardingService(
        IRepository<Company> companyRepository,
        IRepository<Shop> shopRepository,
        IRepository<User> userRepository,
        IRepository<Role, int> roleRepository,
        IRepository<RolePermission, int> rolePermissionRepository,
        IRepository<GstConfiguration> gstConfigRepository,
        IRepository<ShopPreference> preferenceRepository,
        IRepository<Product> productRepository,
        IRepository<PrinterConfiguration> printerRepository,
        IRepository<Invoice> invoiceRepository,
        IRepository<RefreshToken> refreshTokenRepository,
        ISubscriptionService subscriptionService,
        IPasswordHasher passwordHasher,
        IJwtTokenService jwtTokenService,
        ICurrentUserService currentUserService,
        IDateTimeService dateTimeService,
        IUnitOfWork unitOfWork,
        IMemoryCache cache,
        ILogger<TenantOnboardingService> logger,
        ISAdminMonitoringService? monitoringService = null,
        IDistributedCache? distributedCache = null,
        IAppEnvironment? appEnvironment = null,
        IPlatformConfigService? platformConfigService = null)
    {
        _companyRepository = companyRepository;
        _shopRepository = shopRepository;
        _userRepository = userRepository;
        _roleRepository = roleRepository;
        _rolePermissionRepository = rolePermissionRepository;
        _gstConfigRepository = gstConfigRepository;
        _preferenceRepository = preferenceRepository;
        _productRepository = productRepository;
        _printerRepository = printerRepository;
        _invoiceRepository = invoiceRepository;
        _refreshTokenRepository = refreshTokenRepository;
        _subscriptionService = subscriptionService;
        _passwordHasher = passwordHasher;
        _jwtTokenService = jwtTokenService;
        _currentUserService = currentUserService;
        _dateTimeService = dateTimeService;
        _unitOfWork = unitOfWork;
        _cache = cache;
        _logger = logger;
        _monitoringService = monitoringService;
        _distributedCache = distributedCache;
        _appEnvironment = appEnvironment;
        _platformConfigService = platformConfigService;
    }

    private static string OtpCacheKey(string normalizedEmail) => $"reg_otp_{normalizedEmail}";

    private async Task StoreOtpAsync(string email, string otp, TimeSpan ttl, CancellationToken cancellationToken)
    {
        var key = OtpCacheKey(email);
        if (_distributedCache != null)
        {
            await _distributedCache.SetStringAsync(
                key,
                otp,
                new DistributedCacheEntryOptions { AbsoluteExpirationRelativeToNow = ttl },
                cancellationToken);
            return;
        }
        _cache.Set(key, otp, ttl);
    }

    private async Task<string?> ReadOtpAsync(string email, CancellationToken cancellationToken)
    {
        var key = OtpCacheKey(email);
        if (_distributedCache != null)
        {
            return await _distributedCache.GetStringAsync(key, cancellationToken);
        }
        return _cache.TryGetValue(key, out string? expectedOtp) ? expectedOtp : null;
    }

    private async Task RemoveOtpAsync(string email, CancellationToken cancellationToken)
    {
        var key = OtpCacheKey(email);
        if (_distributedCache != null)
        {
            await _distributedCache.RemoveAsync(key, cancellationToken);
            return;
        }
        _cache.Remove(key);
    }

    public async Task<ApiResponse<SendRegistrationOtpResultDto>> SendRegistrationOtpAsync(
        SendRegistrationOtpDto dto,
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(dto.Email) || !dto.Email.Contains('@'))
        {
            return ApiResponse<SendRegistrationOtpResultDto>.Fail("A valid owner email address is required.");
        }
        if (string.IsNullOrWhiteSpace(dto.MobileNumber) || dto.MobileNumber.Trim().Length < 8)
        {
            return ApiResponse<SendRegistrationOtpResultDto>.Fail("A valid mobile number is required.");
        }

        var email = dto.Email.Trim().ToLowerInvariant();
        var duplicateCompany = await _companyRepository.Query()
            .AnyAsync(c => c.Email.ToLower() == email, cancellationToken);
        if (duplicateCompany)
        {
            return ApiResponse<SendRegistrationOtpResultDto>.Fail("An organization with this email is already registered.");
        }

        var effectiveSettings = _platformConfigService != null
            ? await _platformConfigService.ResolveEffectiveSettingsAsync(cancellationToken)
            : null;
        var otpLen = effectiveSettings?.OtpLength is 4 or 6 or 8 ? effectiveSettings.OtpLength : 6;
        var minOtp = (int)Math.Pow(10, otpLen - 1);
        var maxOtp = (int)Math.Pow(10, otpLen) - 1;
        var otp = RandomNumberGenerator.GetInt32(minOtp, maxOtp).ToString();
        var expiryMinutes = effectiveSettings?.OtpExpiryMinutes > 0 ? effectiveSettings.OtpExpiryMinutes : 10;
        await StoreOtpAsync(email, otp, TimeSpan.FromMinutes(expiryMinutes), cancellationToken);

        var deliveredViaProvider = false;
        string deliveryMode;
        string message;

        if (_platformConfigService != null && effectiveSettings != null &&
            (effectiveSettings.EmailConfigured || effectiveSettings.SmsConfigured || effectiveSettings.WhatsAppConfigured))
        {
            var dispatch = await _platformConfigService.SendOtpMessageAsync(
                email,
                dto.MobileNumber.Trim(),
                otp,
                expiryMinutes,
                cancellationToken: cancellationToken);
            deliveredViaProvider = dispatch.Success;
            deliveryMode = dispatch.Success ? (dispatch.Data?.Channel ?? "Email") : "Failed";
            message = dispatch.Success
                ? $"Verification code sent via {deliveryMode} (valid for {expiryMinutes} minutes)."
                : $"Could not deliver verification OTP: {dispatch.Message}";
            if (!dispatch.Success && !(_appEnvironment?.IsDevelopment == true))
            {
                return ApiResponse<SendRegistrationOtpResultDto>.Fail(message);
            }
        }
        else
        {
            var hasEnvSmtp = !string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("SMTP_HOST"));
            deliveredViaProvider = hasEnvSmtp;
            deliveryMode = hasEnvSmtp ? "Email" : "Sandbox";
            var exposeDev = !hasEnvSmtp && (_appEnvironment?.IsDevelopment == true);
            message = hasEnvSmtp
                ? $"Verification code sent to {email}."
                : (exposeDev
                    ? $"Verification code generated (development sandbox valid for {expiryMinutes} minutes)."
                    : "Email/SMS/WhatsApp OTP delivery is not configured yet. Please configure messaging in SAdmin setup.");
        }

        var exposeSandboxPreview = !deliveredViaProvider && (_appEnvironment?.IsDevelopment == true);
        _logger.LogInformation("Generated registration verification OTP for {Email} (Delivered: {Delivered}, Channel: {Mode}, IsDevelopment: {IsDev}).",
            email, deliveredViaProvider, deliveryMode, _appEnvironment?.IsDevelopment ?? false);

        return ApiResponse<SendRegistrationOtpResultDto>.Ok(new SendRegistrationOtpResultDto(
            Sent: true,
            DeliveryMode: deliveryMode,
            Message: message,
            SandboxOtpPreview: exposeSandboxPreview ? otp : null));
    }

    public async Task<ApiResponse<PublicRegisterResponseDto>> RegisterTenantAsync(
        PublicRegisterTenantDto dto,
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(dto.OwnerName) ||
            string.IsNullOrWhiteSpace(dto.Email) ||
            string.IsNullOrWhiteSpace(dto.MobileNumber) ||
            string.IsNullOrWhiteSpace(dto.Username) ||
            string.IsNullOrWhiteSpace(dto.Password) ||
            string.IsNullOrWhiteSpace(dto.ShopName))
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("Owner name, email, mobile number, username, password, and shop name are required.");
        }

        if (!string.Equals(dto.Password, dto.ConfirmPassword, StringComparison.Ordinal))
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("Password and confirmation password do not match.");
        }
        if (dto.Password.Length < 6)
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("Password must be at least 6 characters.");
        }
        if (!Enum.IsDefined(dto.BusinessType))
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("Selected business category is outside ListPos supported scope.");
        }

        var email = dto.Email.Trim().ToLowerInvariant();
        var username = dto.Username.Trim();
        var normalizedUsername = username.ToLowerInvariant();

        // Enforce verification code against shared OTP store
        var expectedOtp = await ReadOtpAsync(email, cancellationToken);
        if (string.IsNullOrWhiteSpace(expectedOtp) ||
            string.IsNullOrWhiteSpace(dto.VerificationCode) ||
            !CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(expectedOtp), Encoding.UTF8.GetBytes(dto.VerificationCode.Trim())))
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("Invalid or expired email verification code.");
        }

        if (await _userRepository.Query().AnyAsync(u => u.Username.ToLower() == normalizedUsername, cancellationToken))
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("Username is already taken. Please choose another.");
        }
        if (await _companyRepository.Query().AnyAsync(c => c.Email.ToLower() == email, cancellationToken))
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail("This email is already registered with another ListPos store.");
        }

        var adminRole = await _roleRepository.FirstOrDefaultAsync(r => r.Name == RoleConstants.Admin, cancellationToken);
        var adminRoleId = adminRole?.Id ?? 2;

        var now = _dateTimeService.UtcNow;
        var tenantCode = $"LP-{now:yyMM}-{Guid.NewGuid().ToString("N")[..6].ToUpperInvariant()}";

        var company = new Company
        {
            AppId = 1,
            TenantCode = tenantCode,
            TenantStatus = TenantStatus.TrialActive,
            CompanyName = dto.ShopName.Trim(),
            LegalName = dto.ShopName.Trim(),
            BusinessType = dto.BusinessType,
            GSTIN = string.IsNullOrWhiteSpace(dto.GSTIN) ? null : dto.GSTIN.Trim().ToUpperInvariant(),
            Email = email,
            MobileNumber = dto.MobileNumber.Trim(),
            IsActive = true,
            CreatedAtUtc = now
        };

        var shop = new Shop
        {
            AppId = 1,
            Company = company,
            ShopName = dto.ShopName.Trim(),
            IsDefault = true,
            AddressLine1 = string.IsNullOrWhiteSpace(dto.AddressLine1) ? "Main Store" : dto.AddressLine1.Trim(),
            City = string.IsNullOrWhiteSpace(dto.City) ? "Chennai" : dto.City.Trim(),
            State = string.IsNullOrWhiteSpace(dto.State) ? "Tamil Nadu" : dto.State.Trim(),
            Pincode = string.IsNullOrWhiteSpace(dto.Pincode) ? "600001" : dto.Pincode.Trim(),
            Country = string.IsNullOrWhiteSpace(dto.Country) ? "India" : dto.Country.Trim(),
            ContactNumber = dto.MobileNumber.Trim(),
            Email = email,
            TimeZone = "India Standard Time",
            CurrencyCode = "INR",
            InvoiceHeader = dto.ShopName.Trim(),
            InvoiceFooter = "Thank You! Visit Again!",
            IsActive = true,
            CreatedAtUtc = now
        };
        company.Shops.Add(shop);

        await _companyRepository.AddAsync(company, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var adminUser = new User
        {
            AppId = 1,
            CompanyId = company.Id,
            ShopId = shop.Id,
            FullName = dto.OwnerName.Trim(),
            Username = username,
            Email = email,
            MobileNumber = dto.MobileNumber.Trim(),
            PasswordHash = _passwordHasher.HashPassword(dto.Password),
            RoleId = adminRoleId,
            IsActive = true,
            CreatedAtUtc = now
        };
        await _userRepository.AddAsync(adminUser, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        company.OwnerUserId = adminUser.Id;
        _companyRepository.Update(company);

        // Initialize baseline tenant GST & shop preference defaults
        await _gstConfigRepository.AddAsync(new GstConfiguration
        {
            CompanyId = company.Id,
            ShopId = shop.Id,
            GSTIN = company.GSTIN ?? string.Empty,
            LegalName = company.CompanyName,
            TradeName = company.CompanyName,
            StateName = shop.State,
            StateCode = "33",
            DefaultPricingIsTaxInclusive = true,
            ShowTaxBreakupOnReceipt = true,
            ShowHsnSummaryOnReceipt = true,
            IsActive = true
        }, cancellationToken);

        await _preferenceRepository.AddAsync(new ShopPreference
        {
            AppId = 1,
            CompanyId = company.Id,
            ShopId = shop.Id,
            EnableEmailInvoicing = true,
            EnableWhatsAppInvoicing = true,
            DefaultGstRate = 5.0m,
            ReceiptHeaderCustom = company.CompanyName,
            ReceiptFooterCustom = "Thank You! Visit Again!",
            AppVersion = "2.0.0"
        }, cancellationToken);

        await _unitOfWork.SaveChangesAsync(cancellationToken);

        // Activate initial free trial on chosen plan (or default free trial plan)
        var subRes = await _subscriptionService.StartTrialForTenantAsync(company.Id, dto.PlanId, cancellationToken);
        if (!subRes.Success || subRes.Data == null)
        {
            return ApiResponse<PublicRegisterResponseDto>.Fail(subRes.Message);
        }

        // Consume OTP once registration succeeds
        await RemoveOtpAsync(email, cancellationToken);

        // Issue immediate JWT session so owner lands directly inside Onboarding Dashboard
        var permissions = await _rolePermissionRepository.Query()
            .Where(rp => rp.RoleId == adminRoleId && rp.Permission != null)
            .Select(rp => rp.Permission!.Code)
            .ToListAsync(cancellationToken);

        var (accessToken, expiresAtUtc) = _jwtTokenService.GenerateAccessToken(adminUser, RoleConstants.Admin, permissions);
        var refreshToken = _jwtTokenService.GenerateRefreshToken(adminUser.Id);
        await _refreshTokenRepository.AddAsync(refreshToken, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var checklist = await BuildChecklistForCompanyAsync(company, cancellationToken);

        var authSession = new LoginResponseDto(
            AccessToken: accessToken,
            RefreshToken: refreshToken.Token,
            ExpiresAtUtc: expiresAtUtc,
            User: new UserDto(
                adminUser.Id,
                adminUser.CompanyId,
                adminUser.ShopId,
                adminUser.FullName,
                adminUser.Username,
                adminUser.Email,
                adminUser.MobileNumber,
                adminUser.RoleId,
                RoleConstants.Admin,
                shop.ShopName,
                adminUser.IsActive,
                adminUser.CreatedAtUtc,
                adminUser.UpdatedAtUtc),
            Permissions: permissions);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "TenantRegistered",
                "Company",
                company.Id.ToString(),
                company.Id,
                shop.Id,
                null,
                $"TenantCode={company.TenantCode}, Owner={adminUser.Username}, Shop={shop.ShopName}",
                cancellationToken);
        }

        return ApiResponse<PublicRegisterResponseDto>.Ok(new PublicRegisterResponseDto(
            CompanyId: company.Id,
            TenantCode: company.TenantCode!,
            ShopId: shop.Id,
            Username: adminUser.Username,
            AuthSession: authSession,
            Subscription: subRes.Data,
            Checklist: checklist), "Tenant registered and trial activated.");
    }

    public async Task<ApiResponse<OnboardingChecklistDto>> GetOnboardingChecklistAsync(CancellationToken cancellationToken = default)
    {
        var companyId = _currentUserService.CompanyId;
        if (!companyId.HasValue || companyId.Value <= 0)
        {
            return ApiResponse<OnboardingChecklistDto>.Fail("Authenticated tenant context is required.");
        }

        var company = await _companyRepository.GetByIdAsync(companyId.Value, cancellationToken);
        if (company == null)
        {
            return ApiResponse<OnboardingChecklistDto>.Fail("Tenant profile not found.");
        }

        var checklist = await BuildChecklistForCompanyAsync(company, cancellationToken);
        return ApiResponse<OnboardingChecklistDto>.Ok(checklist);
    }

    public async Task<ApiResponse> SubmitContactInquiryAsync(
        PublicContactInquiryDto dto,
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(dto.Name) || string.IsNullOrWhiteSpace(dto.Email) || string.IsNullOrWhiteSpace(dto.Message))
        {
            return ApiResponse.Fail("Name, email, and message are required.");
        }

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "PublicContactInquiry",
                "Lead",
                dto.Email.Trim().ToLowerInvariant(),
                null,
                null,
                null,
                $"Name={dto.Name.Trim()}, Phone={dto.Phone}, Subject={dto.Subject}, Msg={dto.Message.Trim()}",
                cancellationToken);
        }

        return ApiResponse.Ok("Thank you! Our team will reach out shortly.");
    }

    private async Task<OnboardingChecklistDto> BuildChecklistForCompanyAsync(Company company, CancellationToken cancellationToken)
    {
        var shopDone = await _shopRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(s => s.CompanyId == company.Id && s.IsActive && !string.IsNullOrWhiteSpace(s.AddressLine1), cancellationToken);

        var gstDone = await _gstConfigRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(g => g.CompanyId == company.Id && (!string.IsNullOrWhiteSpace(g.GSTIN) || g.UpdatedAtUtc != null), cancellationToken);

        var productDone = await _productRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(p => p.CompanyId == company.Id && p.IsActive, cancellationToken);

        var printerCount = await _printerRepository.Query()
            .IgnoreQueryFilters()
            .CountAsync(p => p.CompanyId == company.Id && p.IsActive, cancellationToken);

        var receiptDone = printerCount > 0; // Enhanced in Phase 6 with ReceiptDesignJson check too

        var cashierDone = await _userRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(u => u.CompanyId == company.Id && u.IsActive && u.RoleId == 3, cancellationToken);

        var firstBillDone = await _invoiceRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(i => i.CompanyId == company.Id && i.InvoiceStatus != InvoiceStatus.Cancelled, cancellationToken);

        var steps = new List<OnboardingChecklistStepDto>
        {
            new("shop_profile", "Complete Shop Profile", "Verify store name, address, and contact details.", shopDone, "/company"),
            new("configure_gst", "Configure GST", "Review GSTIN, state code, and tax-inclusive defaults.", gstDone, "/gst-settings"),
            new("add_products", "Add Products", "Add menu items and pricing to start billing.", productDone, "/products"),
            new("configure_receipt", "Configure Receipt", "Customize 58mm / 80mm receipt branding & footer.", receiptDone, "/settings/printer-settings/design"),
            new("configure_printer", "Configure Printer", "Pair your Bluetooth, USB, or LAN thermal printer.", printerCount > 0, "/settings/printer-settings/configuration"),
            new("create_cashier", "Create Cashier Account", "Create a POS cashier login for counter operations.", cashierDone, "/users"),
            new("first_bill", "Complete First Billing", "Process your first live customer invoice.", firstBillDone, "/pos-billing")
        };

        var completed = steps.Count(s => s.Completed);
        var pct = (int)Math.Round(completed * 100.0 / steps.Count);

        company.OnboardingStateJson = JsonSerializer.Serialize(new { completed, total = steps.Count, percentage = pct, updatedAtUtc = _dateTimeService.UtcNow });
        _companyRepository.Update(company);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return new OnboardingChecklistDto(
            company.Id,
            company.CompanyName,
            company.TenantCode,
            completed,
            steps.Count,
            pct,
            steps);
    }
}
