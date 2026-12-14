using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using BillingPOS.Application.Constants;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using FluentValidation;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Distributed;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using ValidationException = BillingPOS.Application.Exceptions.ValidationException;

namespace BillingPOS.Application.Services;

public class AuthService : IAuthService
{
    private readonly IRepository<User> _userRepository;
    private readonly IRepository<Role, int> _roleRepository;
    private readonly IRepository<RolePermission, int> _rolePermissionRepository;
    private readonly IRepository<Permission, int> _permissionRepository;
    private readonly IRepository<RefreshToken> _refreshTokenRepository;
    private readonly IRepository<UserSession> _sessionRepository;
    private readonly IRepository<LoginAuditLog> _auditLogRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IPasswordHasher _passwordHasher;
    private readonly IJwtTokenService _jwtTokenService;
    private readonly IValidator<LoginRequestDto> _loginValidator;
    private readonly IValidator<ChangePasswordDto> _changePasswordValidator;
    private readonly IValidator<ForgotPasswordDto> _forgotPasswordValidator;
    private readonly IMemoryCache? _memoryCache;
    private readonly IRepository<Company>? _companyRepository;
    private readonly IRepository<Shop>? _shopRepository;
    private readonly IRepository<GstConfiguration>? _gstConfigRepository;
    private readonly IRepository<ShopPreference>? _preferenceRepository;
    private readonly ISubscriptionService? _subscriptionService;
    private readonly IDateTimeService? _dateTimeService;
    private readonly IDistributedCache? _distributedCache;
    private readonly IAppEnvironment? _appEnvironment;
    private readonly IPlatformConfigService? _platformConfigService;
    private readonly ISAdminMonitoringService? _monitoringService;
    private readonly ILogger<AuthService>? _logger;

    public AuthService(
        IRepository<User> userRepository,
        IRepository<Role, int> roleRepository,
        IRepository<RolePermission, int> rolePermissionRepository,
        IRepository<Permission, int> permissionRepository,
        IRepository<RefreshToken> refreshTokenRepository,
        IRepository<UserSession> sessionRepository,
        IRepository<LoginAuditLog> auditLogRepository,
        IUnitOfWork unitOfWork,
        IPasswordHasher passwordHasher,
        IJwtTokenService jwtTokenService,
        IValidator<LoginRequestDto> loginValidator,
        IValidator<ChangePasswordDto> changePasswordValidator,
        IValidator<ForgotPasswordDto> forgotPasswordValidator,
        IMemoryCache? memoryCache = null,
        IRepository<Company>? companyRepository = null,
        IRepository<Shop>? shopRepository = null,
        IRepository<GstConfiguration>? gstConfigRepository = null,
        IRepository<ShopPreference>? preferenceRepository = null,
        ISubscriptionService? subscriptionService = null,
        IDateTimeService? dateTimeService = null,
        IDistributedCache? distributedCache = null,
        IAppEnvironment? appEnvironment = null,
        IPlatformConfigService? platformConfigService = null,
        ISAdminMonitoringService? monitoringService = null,
        ILogger<AuthService>? logger = null)
    {
        _userRepository = userRepository;
        _roleRepository = roleRepository;
        _rolePermissionRepository = rolePermissionRepository;
        _permissionRepository = permissionRepository;
        _refreshTokenRepository = refreshTokenRepository;
        _sessionRepository = sessionRepository;
        _auditLogRepository = auditLogRepository;
        _unitOfWork = unitOfWork;
        _passwordHasher = passwordHasher;
        _jwtTokenService = jwtTokenService;
        _loginValidator = loginValidator;
        _changePasswordValidator = changePasswordValidator;
        _forgotPasswordValidator = forgotPasswordValidator;
        _memoryCache = memoryCache;
        _companyRepository = companyRepository;
        _shopRepository = shopRepository;
        _gstConfigRepository = gstConfigRepository;
        _preferenceRepository = preferenceRepository;
        _subscriptionService = subscriptionService;
        _dateTimeService = dateTimeService;
        _distributedCache = distributedCache;
        _appEnvironment = appEnvironment;
        _platformConfigService = platformConfigService;
        _monitoringService = monitoringService;
        _logger = logger;
    }

    public async Task<ApiResponse<LoginResponseDto>> LoginAsync(
        LoginRequestDto request, 
        string? ipAddress = null, 
        string? userAgent = null, 
        CancellationToken cancellationToken = default)
    {
        var validationResult = await _loginValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var normalizedInput = request.Username.Trim();
        var normalizedLower = normalizedInput.ToLowerInvariant();

        // Find user by Username, Email, or Mobile number (AsNoTracking for instant read without change tracking overhead)
        var user = await _userRepository.Query()
            .IgnoreQueryFilters()
            .AsNoTracking()
            .Include(u => u.Role)
            .Include(u => u.Company)
            .Include(u => u.Shop)
            .FirstOrDefaultAsync(u =>
                u.Username.ToLower() == normalizedLower ||
                (u.Email != null && u.Email.ToLower() == normalizedLower) ||
                u.MobileNumber == normalizedInput,
                cancellationToken);

        if (user == null || !_passwordHasher.VerifyPassword(request.Password, user.PasswordHash))
        {
            await LogLoginAttemptAsync(user?.Id, normalizedInput, false, ipAddress, userAgent, request.DeviceId, "Invalid credentials", cancellationToken);
            return ApiResponse<LoginResponseDto>.Fail(
                "Invalid username or password.", 
                ["The credentials provided are incorrect."]);
        }

        if (!user.IsActive)
        {
            await LogLoginAttemptAsync(user.Id, normalizedInput, false, ipAddress, userAgent, request.DeviceId, "User account is inactive", cancellationToken);
            return ApiResponse<LoginResponseDto>.Fail(
                "User account is deactivated.", 
                ["Your account has been deactivated. Please contact your system administrator."]);
        }

        if (!string.Equals(user.Role?.Name, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase))
        {
            if (user.Company != null && !user.Company.IsActive)
            {
                await LogLoginAttemptAsync(user.Id, normalizedInput, false, ipAddress, userAgent, request.DeviceId, "Company is inactive", cancellationToken);
                return ApiResponse<LoginResponseDto>.Fail(
                    "Company account is deactivated.",
                    ["Your company has been deactivated. Please contact platform support."]);
            }

            if (string.Equals(user.Role?.Name, RoleConstants.Cashier, StringComparison.OrdinalIgnoreCase) &&
                (!user.ShopId.HasValue || user.Shop == null || !user.Shop.IsActive))
            {
                await LogLoginAttemptAsync(user.Id, normalizedInput, false, ipAddress, userAgent, request.DeviceId, "Assigned branch is inactive or unassigned", cancellationToken);
                return ApiResponse<LoginResponseDto>.Fail(
                    "Assigned branch is inactive.",
                    ["Your assigned branch is inactive or unassigned. Please contact your company administrator."]);
            }
        }

        return await IssueLoginSessionAsync(
            user,
            user.Role?.Name ?? "User",
            user.Shop?.ShopName,
            normalizedInput,
            ipAddress,
            userAgent,
            request.DeviceId,
            request.DeviceName,
            "Login successful",
            cancellationToken);
    }

    public async Task<ApiResponse<CheckEmailResponseDto>> CheckEmailAsync(
        CheckEmailRequestDto request,
        CancellationToken cancellationToken = default)
    {
        if (!IsValidEmail(request.Email))
        {
            return ApiResponse<CheckEmailResponseDto>.Fail("Please enter a valid email address.");
        }

        var email = request.Email.Trim().ToLowerInvariant();
        var userExists = await _userRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(u => (u.Email != null && u.Email.ToLower() == email) || u.Username.ToLower() == email, cancellationToken);
        var companyExists = _companyRepository != null &&
            await _companyRepository.Query()
                .IgnoreQueryFilters()
                .AnyAsync(c => c.Email.ToLower() == email, cancellationToken);

        if (userExists || companyExists)
        {
            return ApiResponse<CheckEmailResponseDto>.Ok(new CheckEmailResponseDto(
                Exists: true,
                Email: email,
                OtpSent: false,
                OtpLength: 6,
                DeliveryMode: "None",
                Message: "Account found. Enter your PIN or password to sign in."));
        }

        var settings = _platformConfigService != null
            ? await _platformConfigService.ResolveEffectiveSettingsAsync(cancellationToken)
            : null;
        var otpLength = settings?.OtpLength is 4 or 6 or 8 ? settings.OtpLength : 6;

        if (!request.SendOtpIfNew)
        {
            return ApiResponse<CheckEmailResponseDto>.Ok(new CheckEmailResponseDto(
                Exists: false,
                Email: email,
                OtpSent: false,
                OtpLength: otpLength,
                DeliveryMode: "None",
                Message: "New email. Ready for verification."));
        }

        var otpDispatch = await GenerateAndDispatchOtpAsync(
            RegistrationOtpCacheKey(email),
            email,
            mobileNumber: string.Empty,
            primaryChannelOverride: "Email",
            settings: settings,
            cancellationToken: cancellationToken);

        return ApiResponse<CheckEmailResponseDto>.Ok(new CheckEmailResponseDto(
            Exists: false,
            Email: email,
            OtpSent: otpDispatch.Sent,
            OtpLength: otpDispatch.OtpLength,
            DeliveryMode: otpDispatch.DeliveryMode,
            Message: otpDispatch.Message,
            SandboxOtpPreview: otpDispatch.SandboxOtpPreview));
    }

    public async Task<ApiResponse<bool>> VerifyEmailOtpAsync(
        VerifyEmailOtpRequestDto request,
        CancellationToken cancellationToken = default)
    {
        if (!IsValidEmail(request.Email))
        {
            return ApiResponse<bool>.Fail("Please enter a valid email address.");
        }
        if (string.IsNullOrWhiteSpace(request.Otp))
        {
            return ApiResponse<bool>.Fail("Verification code is required.");
        }

        var email = request.Email.Trim().ToLowerInvariant();
        var cacheKey = RegistrationOtpCacheKey(email);
        var expectedOtp = await ReadOtpAsync(cacheKey, cancellationToken);
        if (!IsOtpMatch(expectedOtp, request.Otp))
        {
            return ApiResponse<bool>.Fail("Invalid or expired verification code.");
        }

        var settings = _platformConfigService != null
            ? await _platformConfigService.ResolveEffectiveSettingsAsync(cancellationToken)
            : null;
        var expiryMinutes = settings?.OtpExpiryMinutes > 0 ? settings.OtpExpiryMinutes : 10;
        await StoreOtpAsync(cacheKey, expectedOtp!, TimeSpan.FromMinutes(expiryMinutes), cancellationToken);

        return ApiResponse<bool>.Ok(true, "Email verified successfully.");
    }

    public async Task<ApiResponse<LoginResponseDto>> QuickSignupAsync(
        QuickSignupRequestDto request,
        string? ipAddress = null,
        string? userAgent = null,
        CancellationToken cancellationToken = default)
    {
        if (!IsValidEmail(request.Email))
        {
            return ApiResponse<LoginResponseDto>.Fail("A valid email address is required.");
        }
        if (string.IsNullOrWhiteSpace(request.ShopName))
        {
            return ApiResponse<LoginResponseDto>.Fail("Shop name is required.");
        }
        if (string.IsNullOrWhiteSpace(request.Otp))
        {
            return ApiResponse<LoginResponseDto>.Fail("Verification code is required.");
        }
        if (!IsValidPinOrPassword(request.Pin))
        {
            return ApiResponse<LoginResponseDto>.Fail("PIN must be 4 digits or password must be at least 6 characters.");
        }
        if (_companyRepository == null)
        {
            return ApiResponse<LoginResponseDto>.Fail("Store onboarding repository is not configured.");
        }

        var email = request.Email.Trim().ToLowerInvariant();
        var cacheKey = RegistrationOtpCacheKey(email);
        var expectedOtp = await ReadOtpAsync(cacheKey, cancellationToken);
        if (!IsOtpMatch(expectedOtp, request.Otp))
        {
            return ApiResponse<LoginResponseDto>.Fail("Invalid or expired verification code.");
        }

        var userExists = await _userRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(u => u.Username.ToLower() == email || (u.Email != null && u.Email.ToLower() == email), cancellationToken);
        var companyExists = await _companyRepository.Query()
            .IgnoreQueryFilters()
            .AnyAsync(c => c.Email.ToLower() == email, cancellationToken);
        if (userExists || companyExists)
        {
            return ApiResponse<LoginResponseDto>.Fail("An account with this email is already registered.");
        }

        var adminRole = await _roleRepository.FirstOrDefaultAsync(r => r.Name == RoleConstants.Admin, cancellationToken);
        var adminRoleId = adminRole?.Id ?? 2;
        var now = _dateTimeService?.UtcNow ?? DateTime.UtcNow;
        var shopName = request.ShopName.Trim();
        var ownerName = string.IsNullOrWhiteSpace(request.OwnerName) ? shopName : request.OwnerName.Trim();
        var mobile = string.IsNullOrWhiteSpace(request.MobileNumber) ? "0000000000" : request.MobileNumber.Trim();
        var tenantCode = $"LP-{now:yyMM}-{Guid.NewGuid().ToString("N")[..6].ToUpperInvariant()}";

        var company = new Company
        {
            AppId = 1,
            TenantCode = tenantCode,
            TenantStatus = TenantStatus.TrialActive,
            CompanyName = shopName,
            LegalName = shopName,
            BusinessType = BusinessType.Cafe,
            Email = email,
            MobileNumber = mobile,
            IsActive = true,
            CreatedAtUtc = now
        };

        var shop = new Shop
        {
            AppId = 1,
            Company = company,
            ShopName = shopName,
            IsDefault = true,
            AddressLine1 = "Main Store",
            City = "Chennai",
            State = "Tamil Nadu",
            Pincode = "600001",
            Country = "India",
            ContactNumber = mobile,
            Email = email,
            TimeZone = "India Standard Time",
            CurrencyCode = "INR",
            InvoiceHeader = shopName,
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
            FullName = ownerName,
            Username = email,
            Email = email,
            MobileNumber = string.IsNullOrWhiteSpace(request.MobileNumber) ? null : request.MobileNumber.Trim(),
            PasswordHash = _passwordHasher.HashPassword(request.Pin),
            RoleId = adminRoleId,
            IsActive = true,
            CreatedAtUtc = now
        };
        await _userRepository.AddAsync(adminUser, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        company.OwnerUserId = adminUser.Id;
        _companyRepository.Update(company);

        if (_gstConfigRepository != null)
        {
            await _gstConfigRepository.AddAsync(new GstConfiguration
            {
                CompanyId = company.Id,
                ShopId = shop.Id,
                GSTIN = string.Empty,
                LegalName = shopName,
                TradeName = shopName,
                StateName = shop.State,
                StateCode = "33",
                DefaultPricingIsTaxInclusive = true,
                ShowTaxBreakupOnReceipt = true,
                ShowHsnSummaryOnReceipt = true,
                IsActive = true
            }, cancellationToken);
        }

        if (_preferenceRepository != null)
        {
            await _preferenceRepository.AddAsync(new ShopPreference
            {
                AppId = 1,
                CompanyId = company.Id,
                ShopId = shop.Id,
                EnableEmailInvoicing = true,
                EnableWhatsAppInvoicing = true,
                DefaultGstRate = 5.0m,
                ReceiptHeaderCustom = shopName,
                ReceiptFooterCustom = "Thank You! Visit Again!",
                AppVersion = "2.0.0"
            }, cancellationToken);
        }

        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_subscriptionService != null)
        {
            var subRes = await _subscriptionService.StartTrialForTenantAsync(company.Id, null, cancellationToken);
            if (!subRes.Success || subRes.Data == null)
            {
                return ApiResponse<LoginResponseDto>.Fail(subRes.Message);
            }
        }

        await RemoveOtpAsync(cacheKey, cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "TenantQuickSignup",
                "Company",
                company.Id.ToString(),
                company.Id,
                shop.Id,
                null,
                $"TenantCode={company.TenantCode}, Email={email}, Shop={shop.ShopName}",
                cancellationToken);
        }

        return await IssueLoginSessionAsync(
            adminUser,
            adminRole?.Name ?? RoleConstants.Admin,
            shop.ShopName,
            email,
            ipAddress,
            userAgent,
            deviceId: null,
            deviceName: "Web Quick Signup",
            message: "Store created and signed in successfully.",
            cancellationToken: cancellationToken);
    }

    public async Task<ApiResponse<ForgotPasswordOtpResultDto>> SendForgotPasswordOtpAsync(
        ForgotPasswordOtpRequestDto request,
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(request.Email))
        {
            return ApiResponse<ForgotPasswordOtpResultDto>.Fail("Email address is required.");
        }

        var target = request.Email.Trim().ToLowerInvariant();
        var user = await _userRepository.Query()
            .IgnoreQueryFilters()
            .AsNoTracking()
            .FirstOrDefaultAsync(u =>
                u.IsActive &&
                ((u.Email != null && u.Email.ToLower() == target) || u.Username.ToLower() == target),
                cancellationToken);

        if (user == null || string.IsNullOrWhiteSpace(user.Email))
        {
            return ApiResponse<ForgotPasswordOtpResultDto>.Fail("No active account with a verified email address was found.");
        }

        var normalizedEmail = user.Email.Trim().ToLowerInvariant();
        var settings = _platformConfigService != null
            ? await _platformConfigService.ResolveEffectiveSettingsAsync(cancellationToken)
            : null;
        var primaryOverride = string.IsNullOrWhiteSpace(user.MobileNumber) ? "Email" : null;

        var otpDispatch = await GenerateAndDispatchOtpAsync(
            ForgotPasswordOtpCacheKey(normalizedEmail),
            user.Email.Trim(),
            user.MobileNumber ?? string.Empty,
            primaryChannelOverride: primaryOverride,
            settings: settings,
            cancellationToken: cancellationToken);

        if (!otpDispatch.Sent)
        {
            return ApiResponse<ForgotPasswordOtpResultDto>.Fail(otpDispatch.Message);
        }

        return ApiResponse<ForgotPasswordOtpResultDto>.Ok(new ForgotPasswordOtpResultDto(
            Sent: true,
            DeliveryMode: otpDispatch.DeliveryMode,
            Message: otpDispatch.Message,
            SandboxOtpPreview: otpDispatch.SandboxOtpPreview,
            OtpLength: otpDispatch.OtpLength));
    }

    public async Task<ApiResponse<bool>> ResetPasswordWithOtpAsync(
        ResetPasswordWithOtpDto request,
        CancellationToken cancellationToken = default)
    {
        if (!IsValidEmail(request.Email))
        {
            return ApiResponse<bool>.Fail("Please enter a valid email address.");
        }
        if (string.IsNullOrWhiteSpace(request.Otp))
        {
            return ApiResponse<bool>.Fail("Verification code is required.");
        }
        if (!string.Equals(request.NewPinOrPassword, request.ConfirmPinOrPassword, StringComparison.Ordinal))
        {
            return ApiResponse<bool>.Fail("New PIN/password and confirmation do not match.");
        }
        if (!IsValidPinOrPassword(request.NewPinOrPassword))
        {
            return ApiResponse<bool>.Fail("New PIN must be 4 digits or password must be at least 6 characters.");
        }

        var normalizedEmail = request.Email.Trim().ToLowerInvariant();
        var cacheKey = ForgotPasswordOtpCacheKey(normalizedEmail);
        var expectedOtp = await ReadOtpAsync(cacheKey, cancellationToken);
        if (!IsOtpMatch(expectedOtp, request.Otp))
        {
            return ApiResponse<bool>.Fail("Invalid or expired verification code.");
        }

        var user = await _userRepository.Query()
            .IgnoreQueryFilters()
            .FirstOrDefaultAsync(u =>
                u.IsActive &&
                ((u.Email != null && u.Email.ToLower() == normalizedEmail) || u.Username.ToLower() == normalizedEmail),
                cancellationToken);

        if (user == null)
        {
            return ApiResponse<bool>.Fail("No active account found for this email.");
        }

        await RemoveOtpAsync(cacheKey, cancellationToken);

        var now = _dateTimeService?.UtcNow ?? DateTime.UtcNow;
        user.PasswordHash = _passwordHasher.HashPassword(request.NewPinOrPassword);
        user.UpdatedAtUtc = now;
        _userRepository.Update(user);

        var activeTokens = await _refreshTokenRepository.Query()
            .Where(rt => rt.UserId == user.Id && rt.RevokedAtUtc == null)
            .ToListAsync(cancellationToken);
        foreach (var token in activeTokens)
        {
            token.RevokedAtUtc = now;
            _refreshTokenRepository.Update(token);
        }

        var activeSessions = await _sessionRepository.Query()
            .Where(s => s.UserId == user.Id && !s.IsRevoked)
            .ToListAsync(cancellationToken);
        foreach (var session in activeSessions)
        {
            session.IsRevoked = true;
            session.LastActivityAtUtc = now;
            _sessionRepository.Update(session);
        }

        await _unitOfWork.SaveChangesAsync(cancellationToken);
        return ApiResponse<bool>.Ok(true, "PIN/password reset successfully. You can now sign in.");
    }

    private async Task<ApiResponse<LoginResponseDto>> IssueLoginSessionAsync(
        User user,
        string roleName,
        string? shopName,
        string attemptedIdentifier,
        string? ipAddress,
        string? userAgent,
        string? deviceId,
        string? deviceName,
        string message,
        CancellationToken cancellationToken)
    {
        var permissions = await GetPermissionsForRoleAsync(user.RoleId, roleName, cancellationToken);
        var (accessToken, expiresAtUtc) = _jwtTokenService.GenerateAccessToken(user, roleName, permissions);
        var refreshToken = _jwtTokenService.GenerateRefreshToken(user.Id, ipAddress);

        await _refreshTokenRepository.AddAsync(refreshToken, cancellationToken);

        var now = _dateTimeService?.UtcNow ?? DateTime.UtcNow;
        var session = new UserSession
        {
            UserId = user.Id,
            SessionToken = Guid.NewGuid().ToString("N"),
            DeviceId = deviceId,
            DeviceName = deviceName,
            IpAddress = ipAddress,
            UserAgent = userAgent,
            StartedAtUtc = now,
            LastActivityAtUtc = now,
            ExpiresAtUtc = now.AddDays(7),
            IsRevoked = false
        };
        await _sessionRepository.AddAsync(session, cancellationToken);

        await LogLoginAttemptAsync(user.Id, attemptedIdentifier, true, ipAddress, userAgent, deviceId, null, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var userDto = new UserDto(
            user.Id,
            user.CompanyId,
            user.ShopId,
            user.FullName,
            user.Username,
            user.Email,
            user.MobileNumber,
            user.RoleId,
            roleName,
            shopName,
            user.IsActive,
            user.CreatedAtUtc,
            user.UpdatedAtUtc
        );

        var response = new LoginResponseDto(
            accessToken,
            refreshToken.Token,
            expiresAtUtc,
            userDto,
            permissions
        );

        return ApiResponse<LoginResponseDto>.Ok(response, message);
    }

    private static string RegistrationOtpCacheKey(string normalizedEmail) => $"reg_otp_{normalizedEmail}";
    private static string ForgotPasswordOtpCacheKey(string normalizedEmail) => $"pwd_otp_{normalizedEmail}";

    private static bool IsValidEmail(string? email) =>
        !string.IsNullOrWhiteSpace(email) &&
        Regex.IsMatch(email.Trim(), @"^[^@\s]+@[^@\s]+\.[^@\s]+$");

    private static bool IsValidPinOrPassword(string? value) =>
        !string.IsNullOrEmpty(value) &&
        (Regex.IsMatch(value, @"^\d{4}$") || value.Length >= 6);

    private static bool IsOtpMatch(string? expectedOtp, string? providedOtp)
    {
        if (string.IsNullOrWhiteSpace(expectedOtp) || string.IsNullOrWhiteSpace(providedOtp))
        {
            return false;
        }
        return CryptographicOperations.FixedTimeEquals(
            Encoding.UTF8.GetBytes(expectedOtp),
            Encoding.UTF8.GetBytes(providedOtp.Trim()));
    }

    private async Task StoreOtpAsync(string cacheKey, string otp, TimeSpan ttl, CancellationToken cancellationToken)
    {
        if (_distributedCache != null)
        {
            await _distributedCache.SetStringAsync(
                cacheKey,
                otp,
                new DistributedCacheEntryOptions { AbsoluteExpirationRelativeToNow = ttl },
                cancellationToken);
            return;
        }
        _memoryCache?.Set(cacheKey, otp, ttl);
    }

    private async Task<string?> ReadOtpAsync(string cacheKey, CancellationToken cancellationToken)
    {
        if (_distributedCache != null)
        {
            return await _distributedCache.GetStringAsync(cacheKey, cancellationToken);
        }
        return _memoryCache != null && _memoryCache.TryGetValue(cacheKey, out string? expectedOtp) ? expectedOtp : null;
    }

    private async Task RemoveOtpAsync(string cacheKey, CancellationToken cancellationToken)
    {
        if (_distributedCache != null)
        {
            await _distributedCache.RemoveAsync(cacheKey, cancellationToken);
            return;
        }
        _memoryCache?.Remove(cacheKey);
    }

    private async Task<(bool Sent, int OtpLength, string DeliveryMode, string Message, string? SandboxOtpPreview)> GenerateAndDispatchOtpAsync(
        string cacheKey,
        string email,
        string mobileNumber,
        string? primaryChannelOverride,
        ResolvedPlatformCommunicationSettings? settings,
        CancellationToken cancellationToken)
    {
        var otpLen = settings?.OtpLength is 4 or 6 or 8 ? settings.OtpLength : 6;
        var minOtp = (int)Math.Pow(10, otpLen - 1);
        var maxOtp = (int)Math.Pow(10, otpLen);
        var otp = RandomNumberGenerator.GetInt32(minOtp, maxOtp).ToString();
        var expiryMinutes = settings?.OtpExpiryMinutes > 0 ? settings.OtpExpiryMinutes : 10;

        await StoreOtpAsync(cacheKey, otp, TimeSpan.FromMinutes(expiryMinutes), cancellationToken);

        var deliveredViaProvider = false;
        string deliveryMode;
        string message;

        if (_platformConfigService != null && settings != null &&
            (settings.EmailConfigured || settings.SmsConfigured || settings.WhatsAppConfigured))
        {
            var dispatch = await _platformConfigService.SendOtpMessageAsync(
                email,
                mobileNumber,
                otp,
                expiryMinutes,
                primaryChannelOverride: primaryChannelOverride,
                cancellationToken: cancellationToken);
            deliveredViaProvider = dispatch.Success;
            deliveryMode = dispatch.Success ? (dispatch.Data?.Channel ?? "Email") : "Failed";
            message = dispatch.Success
                ? $"Verification code sent via {deliveryMode} (valid for {expiryMinutes} minutes)."
                : $"Could not deliver verification OTP: {dispatch.Message}";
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
                    : "Email/SMS/WhatsApp OTP delivery is not configured yet. Please contact support or configure messaging in SAdmin setup.");
        }

        var exposeSandboxPreview = !deliveredViaProvider && (_appEnvironment?.IsDevelopment == true);
        var sent = deliveredViaProvider || exposeSandboxPreview;

        _logger?.LogInformation(
            "OTP generated for {Email} (Key={CacheKey}, Sent={Sent}, Mode={Mode}, IsDev={IsDev}).",
            email, cacheKey, sent, deliveryMode, _appEnvironment?.IsDevelopment ?? false);

        return (sent, otpLen, deliveryMode, message, exposeSandboxPreview ? otp : null);
    }

    public async Task<ApiResponse<LoginResponseDto>> RefreshTokenAsync(
        RefreshTokenRequestDto request, 
        string? ipAddress = null, 
        CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(request.RefreshToken))
        {
            return ApiResponse<LoginResponseDto>.Fail("Refresh token is required.");
        }

        var tokenRecord = await _refreshTokenRepository.Query()
            .Include(rt => rt.User)
            .ThenInclude(u => u.Role)
            .Include(rt => rt.User)
            .ThenInclude(u => u.Company)
            .Include(rt => rt.User)
            .ThenInclude(u => u.Shop)
            .FirstOrDefaultAsync(rt => rt.Token == request.RefreshToken, cancellationToken);

        if (tokenRecord == null || !tokenRecord.IsActive)
        {
            return ApiResponse<LoginResponseDto>.Fail("Invalid or expired refresh token.");
        }

        var user = tokenRecord.User;
        if (!user.IsActive)
        {
            return ApiResponse<LoginResponseDto>.Fail("User account is inactive.");
        }

        if (!string.Equals(user.Role?.Name, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase))
        {
            if (user.Company != null && !user.Company.IsActive)
            {
                return ApiResponse<LoginResponseDto>.Fail("Company account is inactive.");
            }
            if (string.Equals(user.Role?.Name, RoleConstants.Cashier, StringComparison.OrdinalIgnoreCase) &&
                (!user.ShopId.HasValue || user.Shop == null || !user.Shop.IsActive))
            {
                return ApiResponse<LoginResponseDto>.Fail("Assigned branch is inactive or unassigned.");
            }
        }

        // Revoke current token and generate new one (rotation)
        var newRefreshToken = _jwtTokenService.GenerateRefreshToken(user.Id, ipAddress);
        tokenRecord.RevokedAtUtc = DateTime.UtcNow;
        tokenRecord.RevokedByIp = ipAddress;
        tokenRecord.ReplacedByToken = newRefreshToken.Token;

        await _refreshTokenRepository.AddAsync(newRefreshToken, cancellationToken);

        var permissions = await GetPermissionsForRoleAsync(user.RoleId, user.Role?.Name, cancellationToken);
        var (accessToken, expiresAtUtc) = _jwtTokenService.GenerateAccessToken(user, user.Role?.Name ?? "User", permissions);

        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var userDto = new UserDto(
            user.Id,
            user.CompanyId,
            user.ShopId,
            user.FullName,
            user.Username,
            user.Email,
            user.MobileNumber,
            user.RoleId,
            user.Role?.Name ?? "User",
            user.Shop?.ShopName,
            user.IsActive,
            user.CreatedAtUtc,
            user.UpdatedAtUtc
        );

        var response = new LoginResponseDto(
            accessToken,
            newRefreshToken.Token,
            expiresAtUtc,
            userDto,
            permissions
        );

        return ApiResponse<LoginResponseDto>.Ok(response, "Token refreshed successfully");
    }

    public async Task<ApiResponse<bool>> LogoutAsync(
        LogoutRequestDto request, 
        CancellationToken cancellationToken = default)
    {
        long? userId = null;
        if (!string.IsNullOrWhiteSpace(request.RefreshToken))
        {
            var token = await _refreshTokenRepository.FirstOrDefaultAsync(
                rt => rt.Token == request.RefreshToken, 
                cancellationToken);

            if (token != null)
            {
                userId = token.UserId;
                if (token.RevokedAtUtc == null)
                {
                    token.RevokedAtUtc = DateTime.UtcNow;
                    _refreshTokenRepository.Update(token);
                }
            }
        }

        if (userId.HasValue)
        {
            var activeSessions = await _sessionRepository.FindAsync(
                s => s.UserId == userId.Value && !s.IsRevoked,
                cancellationToken);
            foreach (var session in activeSessions)
            {
                session.IsRevoked = true;
                session.LastActivityAtUtc = DateTime.UtcNow;
                _sessionRepository.Update(session);
            }
        }

        await _unitOfWork.SaveChangesAsync(cancellationToken);
        return ApiResponse<bool>.Ok(true, "Logged out successfully");
    }

    public async Task<ApiResponse<bool>> ChangePasswordAsync(
        long userId, 
        ChangePasswordDto request, 
        CancellationToken cancellationToken = default)
    {
        var validationResult = await _changePasswordValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var user = await _userRepository.GetByIdAsync(userId, cancellationToken);
        if (user == null)
        {
            return ApiResponse<bool>.Fail("User not found.");
        }

        if (!_passwordHasher.VerifyPassword(request.CurrentPassword, user.PasswordHash))
        {
            return ApiResponse<bool>.Fail("Current password does not match.");
        }

        user.PasswordHash = _passwordHasher.HashPassword(request.NewPassword);
        user.UpdatedAtUtc = DateTime.UtcNow;

        _userRepository.Update(user);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return ApiResponse<bool>.Ok(true, "Password changed successfully.");
    }

    public async Task<ApiResponse<bool>> ForgotPasswordAsync(
        ForgotPasswordDto request, 
        CancellationToken cancellationToken = default)
    {
        var validationResult = await _forgotPasswordValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var target = request.UsernameOrEmail.Trim().ToLowerInvariant();
        var user = await _userRepository.FirstOrDefaultAsync(
            u => u.Username.ToLower() == target || (u.Email != null && u.Email.ToLower() == target), 
            cancellationToken);

        // Do not fake email/OTP delivery when no SMTP/OTP provider is configured
        return ApiResponse<bool>.Fail(
            "Self-service password reset delivery is not configured on this server. Please contact your Company Admin or Super Admin to reset your password.");
    }

    private async Task<List<string>> GetPermissionsForRoleAsync(int roleId, string? roleName = null, CancellationToken cancellationToken = default)
    {
        if (string.Equals(roleName, "SAdmin", StringComparison.OrdinalIgnoreCase))
        {
            // SAdmin has all permissions - instant compile-time constants, 0 DB round trips
            return AppPermissions.AllPermissions.Select(p => p.Code).ToList();
        }

        var cacheKey = $"role_perms_{roleId}";
        if (_memoryCache != null && _memoryCache.TryGetValue(cacheKey, out List<string>? cachedPerms) && cachedPerms != null)
        {
            return cachedPerms;
        }

        var rolePermissions = await _rolePermissionRepository.Query()
            .AsNoTracking()
            .Include(rp => rp.Permission)
            .Where(rp => rp.RoleId == roleId)
            .Select(rp => rp.Permission.Code)
            .ToListAsync(cancellationToken);

        _memoryCache?.Set(cacheKey, rolePermissions, TimeSpan.FromMinutes(30));

        return rolePermissions;
    }

    private async Task LogLoginAttemptAsync(
        long? userId, 
        string username, 
        bool isSuccess, 
        string? ipAddress, 
        string? userAgent, 
        string? deviceId, 
        string? failureReason, 
        CancellationToken cancellationToken)
    {
        try
        {
            var log = new LoginAuditLog
            {
                UserId = userId,
                UsernameAttempted = username,
                IsSuccess = isSuccess,
                IpAddress = ipAddress,
                UserAgent = userAgent,
                DeviceId = deviceId,
                FailureReason = failureReason,
                AttemptedAtUtc = DateTime.UtcNow
            };

            await _auditLogRepository.AddAsync(log, cancellationToken);
        }
        catch
        {
            // Logging audit failure should not break auth pipeline
        }
    }
}

