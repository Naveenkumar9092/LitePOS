using BillingPOS.Application.DTOs;
using BillingPOS.Application.Exceptions;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using FluentValidation;
using Microsoft.EntityFrameworkCore;
using ValidationException = BillingPOS.Application.Exceptions.ValidationException;

namespace BillingPOS.Application.Services;

public class UserService : IUserService
{
    private readonly IRepository<User> _userRepository;
    private readonly IRepository<Role, int> _roleRepository;
    private readonly IRepository<Permission, int> _permissionRepository;
    private readonly IRepository<RolePermission, int> _rolePermissionRepository;
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<Shop> _shopRepository;
    private readonly IRepository<LoginAuditLog> _auditLogRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IPasswordHasher _passwordHasher;
    private readonly ICurrentUserService _currentUserService;
    private readonly IValidator<CreateUserDto> _createValidator;
    private readonly IValidator<UpdateUserDto> _updateValidator;
    private readonly ISAdminMonitoringService? _monitoringService;
    private readonly ISubscriptionService? _subscriptionService;

    public UserService(
        IRepository<User> userRepository,
        IRepository<Role, int> roleRepository,
        IRepository<Permission, int> permissionRepository,
        IRepository<RolePermission, int> rolePermissionRepository,
        IRepository<Company> companyRepository,
        IRepository<Shop> shopRepository,
        IRepository<LoginAuditLog> auditLogRepository,
        IUnitOfWork unitOfWork,
        IPasswordHasher passwordHasher,
        ICurrentUserService currentUserService,
        IValidator<CreateUserDto> createValidator,
        IValidator<UpdateUserDto> updateValidator,
        ISAdminMonitoringService? monitoringService = null,
        ISubscriptionService? subscriptionService = null)
    {
        _userRepository = userRepository;
        _roleRepository = roleRepository;
        _permissionRepository = permissionRepository;
        _rolePermissionRepository = rolePermissionRepository;
        _companyRepository = companyRepository;
        _shopRepository = shopRepository;
        _auditLogRepository = auditLogRepository;
        _unitOfWork = unitOfWork;
        _passwordHasher = passwordHasher;
        _currentUserService = currentUserService;
        _createValidator = createValidator;
        _updateValidator = updateValidator;
        _monitoringService = monitoringService;
        _subscriptionService = subscriptionService;
    }

    public async Task<ApiResponse<UserDto>> CreateUserAsync(
        CreateUserDto request, 
        CancellationToken cancellationToken = default)
    {
        var validationResult = await _createValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var normalizedUsername = request.Username.Trim().ToLowerInvariant();

        var existingUser = await _userRepository.FirstOrDefaultAsync(
            u => u.Username.ToLower() == normalizedUsername, 
            cancellationToken);

        if (existingUser != null)
        {
            return ApiResponse<UserDto>.Fail(
                "Username already exists.", 
                ["A user with this username is already registered. Please choose another."]);
        }

        var role = await _roleRepository.GetByIdAsync(request.RoleId, cancellationToken);
        if (role == null || !role.IsActive)
        {
            return ApiResponse<UserDto>.Fail("Specified role is invalid or inactive.");
        }

        if (_currentUserService.Role == RoleConstants.Cashier)
        {
            return ApiResponse<UserDto>.Fail("Cashiers are not authorized to create user accounts.");
        }

        if (_currentUserService.Role == RoleConstants.Admin && role.Name != RoleConstants.Cashier)
        {
            return ApiResponse<UserDto>.Fail("Company Administrators can only create Cashier accounts.");
        }

        // Multi-Tenant Company & Shop Assignment (SAdmin is platform-level: no AppId, CompanyId, or ShopId)
        long? targetAppId = null;
        long? targetCompanyId = null;
        long? targetShopId = null;

        if (!string.Equals(role.Name, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase))
        {
            targetAppId = _currentUserService.AppId ?? 1;
            targetShopId = request.ShopId;

            if (_currentUserService.Role == RoleConstants.Admin && _currentUserService.CompanyId.HasValue)
            {
                // Admin can only create Cashiers/Users for their own company
                targetCompanyId = _currentUserService.CompanyId.Value;
                if (targetShopId == null)
                {
                    var shop = await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == targetCompanyId, cancellationToken);
                    targetShopId = shop?.Id ?? _currentUserService.ShopId;
                }
            }
            else if (request.CompanyId.HasValue && request.CompanyId.Value > 0)
            {
                // Specific company explicitly requested (e.g. by SAdmin)
                var comp = await _companyRepository.GetByIdAsync(request.CompanyId.Value, cancellationToken);
                if (comp != null)
                {
                    targetCompanyId = comp.Id;
                    if (targetShopId == null)
                    {
                        var shop = await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == targetCompanyId, cancellationToken);
                        targetShopId = shop?.Id;
                    }
                }
                else
                {
                    var fallbackCompany = await _companyRepository.FirstOrDefaultAsync(c => c.IsActive, cancellationToken);
                    if (fallbackCompany == null)
                    {
                        return ApiResponse<UserDto>.Fail("Company must be configured before registering users.");
                    }
                    targetCompanyId = fallbackCompany.Id;
                }
            }
            else if (!string.IsNullOrWhiteSpace(request.CompanyName))
            {
                // SAdmin registering a new Admin along with a new store/company
                var newCompany = new Company
                {
                    CompanyName = request.CompanyName.Trim(),
                    LegalName = request.CompanyName.Trim(),
                    BusinessType = BusinessType.Cafe,
                    Email = request.Email?.Trim().ToLowerInvariant() ?? $"{request.Username.Trim().ToLower()}@litepos.com",
                    MobileNumber = request.MobileNumber?.Trim() ?? "9876543210",
                    IsActive = true,
                    CreatedAtUtc = DateTime.UtcNow
                };
                await _companyRepository.AddAsync(newCompany, cancellationToken);
                await _unitOfWork.SaveChangesAsync(cancellationToken);

                var newShop = new Shop
                {
                    CompanyId = newCompany.Id,
                    ShopName = newCompany.CompanyName,
                    AddressLine1 = "Main Store",
                    City = "Chennai",
                    State = "Tamil Nadu",
                    Pincode = "600001",
                    Country = "India",
                    ContactNumber = newCompany.MobileNumber,
                    Email = newCompany.Email,
                    TimeZone = "Asia/Kolkata",
                    CurrencyCode = "INR",
                    IsActive = true,
                    CreatedAtUtc = DateTime.UtcNow
                };
                await _shopRepository.AddAsync(newShop, cancellationToken);
                await _unitOfWork.SaveChangesAsync(cancellationToken);

                targetCompanyId = newCompany.Id;
                targetShopId = newShop.Id;
            }
            else
            {
                // Fallback to active company
                var company = await _companyRepository.FirstOrDefaultAsync(c => c.IsActive, cancellationToken);
                if (company == null)
                {
                    return ApiResponse<UserDto>.Fail("Company must be configured before registering users.");
                }
                targetCompanyId = company.Id;
                if (targetShopId == null)
                {
                    var shop = await _shopRepository.FirstOrDefaultAsync(s => s.CompanyId == company.Id, cancellationToken);
                    targetShopId = shop?.Id;
                }
            }

            // Validate explicit ShopId belongs to targetCompanyId
            if (targetShopId.HasValue)
            {
                var validShop = await _shopRepository.FirstOrDefaultAsync(
                    s => s.Id == targetShopId.Value && s.CompanyId == targetCompanyId && s.IsActive,
                    cancellationToken);
                if (validShop == null)
                {
                    return ApiResponse<UserDto>.Fail("Specified branch/shop does not belong to the target company.");
                }
            }

            // Enforce SaaS configurable MaxCashierUsers limit when adding Cashiers
            if (_subscriptionService != null &&
                targetCompanyId.HasValue &&
                string.Equals(role.Name, RoleConstants.Cashier, StringComparison.OrdinalIgnoreCase))
            {
                var seatCheck = await _subscriptionService.EnsureCanAddCashierAsync(targetCompanyId.Value, cancellationToken);
                if (!seatCheck.Success)
                {
                    return ApiResponse<UserDto>.Fail(seatCheck.Message);
                }
            }
        }

        var user = new User
        {
            AppId = targetAppId,
            CompanyId = targetCompanyId,
            ShopId = targetShopId,
            FullName = request.FullName.Trim(),
            Username = request.Username.Trim(),
            Email = request.Email?.Trim().ToLowerInvariant(),
            MobileNumber = request.MobileNumber?.Trim(),
            PasswordHash = _passwordHasher.HashPassword(request.Password),
            RoleId = request.RoleId,
            IsActive = true,
            CreatedAtUtc = DateTime.UtcNow
        };

        await _userRepository.AddAsync(user, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "UserCreated",
                "User",
                user.Id.ToString(),
                user.CompanyId,
                user.ShopId,
                null,
                $"Username={user.Username}, Role={role.Name}, ShopId={user.ShopId}",
                cancellationToken);
        }

        // Fetch back with navigations
        var shopInfo = targetShopId.HasValue ? await _shopRepository.GetByIdAsync(targetShopId.Value, cancellationToken) : null;

        var dto = new UserDto(
            user.Id,
            user.CompanyId,
            user.ShopId,
            user.FullName,
            user.Username,
            user.Email,
            user.MobileNumber,
            user.RoleId,
            role.Name,
            shopInfo?.ShopName,
            user.IsActive,
            user.CreatedAtUtc,
            user.UpdatedAtUtc
        );

        return ApiResponse<UserDto>.Ok(dto, "User created successfully.");
    }

    public async Task<ApiResponse<PagedResult<UserDto>>> GetUsersAsync(
        int pageNumber = 1, 
        int pageSize = 20, 
        string? search = null, 
        int? roleId = null, 
        bool? isActive = null, 
        CancellationToken cancellationToken = default)
    {
        var query = _userRepository.Query()
            .Include(u => u.Role)
            .Include(u => u.Shop)
            .AsNoTracking();

        // Enforce Multi-Tenant Data Isolation
        if (_currentUserService.Role != RoleConstants.SAdmin && _currentUserService.CompanyId.HasValue)
        {
            query = query.Where(u => u.CompanyId == _currentUserService.CompanyId.Value);
        }

        if (!string.IsNullOrWhiteSpace(search))
        {
            var term = search.Trim().ToLower();
            query = query.Where(u =>
                u.FullName.ToLower().Contains(term) ||
                u.Username.ToLower().Contains(term) ||
                (u.Email != null && u.Email.ToLower().Contains(term)) ||
                (u.MobileNumber != null && u.MobileNumber.Contains(term)));
        }

        if (roleId.HasValue && roleId.Value > 0)
        {
            query = query.Where(u => u.RoleId == roleId.Value);
        }

        if (isActive.HasValue)
        {
            query = query.Where(u => u.IsActive == isActive.Value);
        }

        var totalCount = await query.CountAsync(cancellationToken);

        var users = await query
            .OrderBy(u => u.RoleId)
            .ThenBy(u => u.FullName)
            .Skip((pageNumber - 1) * pageSize)
            .Take(pageSize)
            .Select(u => new UserDto(
                u.Id,
                u.CompanyId,
                u.ShopId,
                u.FullName,
                u.Username,
                u.Email,
                u.MobileNumber,
                u.RoleId,
                u.Role.Name,
                u.Shop != null ? u.Shop.ShopName : null,
                u.IsActive,
                u.CreatedAtUtc,
                u.UpdatedAtUtc
            ))
            .ToListAsync(cancellationToken);

        var pagedResult = new PagedResult<UserDto>(users, totalCount, pageNumber, pageSize);

        return ApiResponse<PagedResult<UserDto>>.Ok(pagedResult);
    }

    public async Task<ApiResponse<UserDto>> GetUserByIdAsync(long id, CancellationToken cancellationToken = default)
    {
        var user = await _userRepository.Query()
            .Include(u => u.Role)
            .Include(u => u.Shop)
            .FirstOrDefaultAsync(u => u.Id == id, cancellationToken);

        if (user == null ||
            (_currentUserService.Role != RoleConstants.SAdmin &&
             (_currentUserService.IsAuthenticated && (!_currentUserService.CompanyId.HasValue || user.CompanyId != _currentUserService.CompanyId.Value))))
        {
            return ApiResponse<UserDto>.Fail("User not found.");
        }

        var dto = new UserDto(
            user.Id,
            user.CompanyId,
            user.ShopId,
            user.FullName,
            user.Username,
            user.Email,
            user.MobileNumber,
            user.RoleId,
            user.Role.Name,
            user.Shop?.ShopName,
            user.IsActive,
            user.CreatedAtUtc,
            user.UpdatedAtUtc
        );

        return ApiResponse<UserDto>.Ok(dto);
    }

    public async Task<ApiResponse<UserDto>> UpdateUserAsync(
        long id, 
        UpdateUserDto request, 
        CancellationToken cancellationToken = default)
    {
        var validationResult = await _updateValidator.ValidateAsync(request, cancellationToken);
        if (!validationResult.IsValid)
        {
            throw new ValidationException(validationResult.Errors.Select(e => e.ErrorMessage));
        }

        var user = await _userRepository.Query()
            .Include(u => u.Role)
            .Include(u => u.Shop)
            .FirstOrDefaultAsync(u => u.Id == id, cancellationToken);

        if (user == null ||
            (_currentUserService.Role != RoleConstants.SAdmin &&
             (_currentUserService.IsAuthenticated && (!_currentUserService.CompanyId.HasValue || user.CompanyId != _currentUserService.CompanyId.Value))))
        {
            return ApiResponse<UserDto>.Fail("User not found.");
        }

        var role = await _roleRepository.GetByIdAsync(request.RoleId, cancellationToken);
        if (role == null || !role.IsActive)
        {
            return ApiResponse<UserDto>.Fail("Specified role is invalid.");
        }

        if (_currentUserService.Role == RoleConstants.Admin &&
            (user.Role.Name != RoleConstants.Cashier || role.Name != RoleConstants.Cashier))
        {
            return ApiResponse<UserDto>.Fail("Company Administrators can only manage Cashier accounts.");
        }

        if (request.ShopId.HasValue)
        {
            var shop = await _shopRepository.FirstOrDefaultAsync(
                s => s.Id == request.ShopId.Value && s.CompanyId == user.CompanyId && s.IsActive,
                cancellationToken);
            if (shop == null)
            {
                return ApiResponse<UserDto>.Fail("Specified branch/shop does not belong to this user's company.");
            }
        }

        var prevValues = $"RoleId={user.RoleId}, ShopId={user.ShopId}, FullName={user.FullName}";
        user.FullName = request.FullName.Trim();
        user.Email = request.Email?.Trim().ToLowerInvariant();
        user.MobileNumber = request.MobileNumber?.Trim();
        user.RoleId = request.RoleId;
        if (request.ShopId.HasValue)
        {
            user.ShopId = request.ShopId;
        }
        user.UpdatedAtUtc = DateTime.UtcNow;

        _userRepository.Update(user);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "UserUpdated",
                "User",
                user.Id.ToString(),
                user.CompanyId,
                user.ShopId,
                prevValues,
                $"RoleId={user.RoleId}, ShopId={user.ShopId}, FullName={user.FullName}",
                cancellationToken);
        }

        var dto = new UserDto(
            user.Id,
            user.CompanyId,
            user.ShopId,
            user.FullName,
            user.Username,
            user.Email,
            user.MobileNumber,
            user.RoleId,
            role.Name,
            user.Shop?.ShopName,
            user.IsActive,
            user.CreatedAtUtc,
            user.UpdatedAtUtc
        );

        return ApiResponse<UserDto>.Ok(dto, "User updated successfully.");
    }

    public async Task<ApiResponse<bool>> UpdateUserStatusAsync(
        long id, 
        bool isActive, 
        CancellationToken cancellationToken = default)
    {
        var user = await _userRepository.Query()
            .Include(u => u.Role)
            .FirstOrDefaultAsync(u => u.Id == id, cancellationToken);

        if (user == null ||
            (_currentUserService.Role != RoleConstants.SAdmin &&
             (_currentUserService.IsAuthenticated && (!_currentUserService.CompanyId.HasValue || user.CompanyId != _currentUserService.CompanyId.Value))))
        {
            return ApiResponse<bool>.Fail("User not found.");
        }

        // Prevent deactivating the last active SAdmin
        if (!isActive && user.Role.Name == "SAdmin")
        {
            var activeSAdminCount = await _userRepository.CountAsync(
                u => u.RoleId == user.RoleId && u.IsActive && u.Id != id, 
                cancellationToken);

            if (activeSAdminCount == 0)
            {
                return ApiResponse<bool>.Fail("Cannot deactivate the only active Super Administrator.");
            }
        }

        var prevActive = user.IsActive;
        user.IsActive = isActive;
        user.UpdatedAtUtc = DateTime.UtcNow;

        _userRepository.Update(user);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                isActive ? "UserActivated" : "UserDeactivated",
                "User",
                user.Id.ToString(),
                user.CompanyId,
                user.ShopId,
                $"IsActive={prevActive}",
                $"IsActive={isActive}",
                cancellationToken);
        }

        return ApiResponse<bool>.Ok(true, $"User status set to {(isActive ? "Active" : "Inactive")}.");
    }

    public async Task<ApiResponse<List<RoleDto>>> GetRolesAsync(CancellationToken cancellationToken = default)
    {
        var roles = await _roleRepository.Query()
            .Include(r => r.RolePermissions)
            .ThenInclude(rp => rp.Permission)
            .ToListAsync(cancellationToken);

        var dtos = roles.Select(r => new RoleDto(
            r.Id,
            r.Name,
            r.Description,
            r.IsActive,
            r.RolePermissions.Select(rp => rp.Permission.Code).ToList()
        )).ToList();

        return ApiResponse<List<RoleDto>>.Ok(dtos);
    }

    public async Task<ApiResponse<List<PermissionDto>>> GetPermissionsAsync(CancellationToken cancellationToken = default)
    {
        var permissions = await _permissionRepository.GetAllAsync(cancellationToken);
        var dtos = permissions.OrderBy(p => p.Category).ThenBy(p => p.Name).Select(p => new PermissionDto(
            p.Id,
            p.Code,
            p.Name,
            p.Category,
            p.Description
        )).ToList();

        return ApiResponse<List<PermissionDto>>.Ok(dtos);
    }

    public async Task<ApiResponse<bool>> UpdateRolePermissionsAsync(
        int roleId, 
        List<int> permissionIds, 
        CancellationToken cancellationToken = default)
    {
        var role = await _roleRepository.GetByIdAsync(roleId, cancellationToken);
        if (role == null)
        {
            return ApiResponse<bool>.Fail("Role not found.");
        }

        var existingRolePermissions = await _rolePermissionRepository.FindAsync(
            rp => rp.RoleId == roleId, 
            cancellationToken);

        _rolePermissionRepository.RemoveRange(existingRolePermissions);

        var newRolePermissions = permissionIds.Select(pId => new RolePermission
        {
            RoleId = roleId,
            PermissionId = pId
        }).ToList();

        await _rolePermissionRepository.AddRangeAsync(newRolePermissions, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return ApiResponse<bool>.Ok(true, "Role permissions updated successfully.");
    }

    public async Task<ApiResponse<List<LoginAuditLogDto>>> GetLoginAuditLogsAsync(
        int limit = 100, 
        CancellationToken cancellationToken = default)
    {
        var query = _auditLogRepository.Query()
            .Include(l => l.User)
            .AsQueryable();

        if (!string.Equals(_currentUserService.Role, "SAdmin", StringComparison.OrdinalIgnoreCase))
        {
            var companyId = _currentUserService.CompanyId ?? 0;
            if (companyId <= 0)
            {
                return ApiResponse<List<LoginAuditLogDto>>.Fail("Company context is required.");
            }
            query = query.Where(l => l.User != null && l.User.CompanyId == companyId);
        }

        var logs = await query
            .OrderByDescending(l => l.AttemptedAtUtc)
            .Take(limit)
            .Select(l => new LoginAuditLogDto(
                l.Id,
                l.UserId,
                l.UsernameAttempted,
                l.IsSuccess,
                l.IpAddress,
                l.DeviceId,
                l.FailureReason,
                l.AttemptedAtUtc
            ))
            .ToListAsync(cancellationToken);

        return ApiResponse<List<LoginAuditLogDto>>.Ok(logs);
    }
}
