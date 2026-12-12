using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace BillingPOS.Application.Services;

public class ApplicationService : IApplicationService
{
    private readonly IRepository<PosApplication> _appRepository;
    private readonly IRepository<Company> _companyRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IDateTimeService _dateTimeService;
    private readonly ICurrentUserService _currentUserService;
    private readonly ISAdminMonitoringService? _monitoringService;

    public ApplicationService(
        IRepository<PosApplication> appRepository,
        IRepository<Company> companyRepository,
        IUnitOfWork unitOfWork,
        IDateTimeService dateTimeService,
        ICurrentUserService currentUserService,
        ISAdminMonitoringService? monitoringService = null)
    {
        _appRepository = appRepository;
        _companyRepository = companyRepository;
        _unitOfWork = unitOfWork;
        _dateTimeService = dateTimeService;
        _currentUserService = currentUserService;
        _monitoringService = monitoringService;
    }

    public async Task<ApiResponse<List<ApplicationDto>>> GetApplicationsAsync(CancellationToken cancellationToken = default)
    {
        var apps = await _appRepository.Query().AsNoTracking()
            .OrderBy(a => a.Id)
            .ToListAsync(cancellationToken);

        var companyCounts = await _companyRepository.Query().AsNoTracking()
            .GroupBy(c => c.AppId)
            .Select(g => new { AppId = g.Key, Count = g.Count() })
            .ToDictionaryAsync(x => x.AppId, x => x.Count, cancellationToken);

        var dtos = apps.Select(a => new ApplicationDto(
            a.Id,
            a.AppName,
            a.AppCode,
            a.Description,
            a.DefaultCurrencyCode,
            a.DefaultTimeZone,
            a.DefaultGstRate,
            a.IsActive,
            companyCounts.GetValueOrDefault(a.Id, 0),
            a.CreatedAtUtc,
            a.UpdatedAtUtc
        )).ToList();

        return ApiResponse<List<ApplicationDto>>.Ok(dtos);
    }

    public async Task<ApiResponse<ApplicationDto>> GetApplicationByIdAsync(long id, CancellationToken cancellationToken = default)
    {
        var app = await _appRepository.GetByIdAsync(id, cancellationToken);
        if (app == null)
        {
            return ApiResponse<ApplicationDto>.Fail("Application not found.");
        }

        var count = await _companyRepository.CountAsync(c => c.AppId == id, cancellationToken);
        return ApiResponse<ApplicationDto>.Ok(new ApplicationDto(
            app.Id,
            app.AppName,
            app.AppCode,
            app.Description,
            app.DefaultCurrencyCode,
            app.DefaultTimeZone,
            app.DefaultGstRate,
            app.IsActive,
            count,
            app.CreatedAtUtc,
            app.UpdatedAtUtc
        ));
    }

    public async Task<ApiResponse<ApplicationDto>> CreateApplicationAsync(CreateApplicationDto dto, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(dto.AppName) || string.IsNullOrWhiteSpace(dto.AppCode))
        {
            return ApiResponse<ApplicationDto>.Fail("Application name and code are required.");
        }

        var normalizedName = dto.AppName.Trim();
        var normalizedCode = dto.AppCode.Trim().ToUpperInvariant();

        var duplicate = await _appRepository.Query()
            .AnyAsync(a => a.AppCode.ToUpper() == normalizedCode || a.AppName.ToLower() == normalizedName.ToLower(), cancellationToken);

        if (duplicate)
        {
            return ApiResponse<ApplicationDto>.Fail($"An application with code '{normalizedCode}' or name '{normalizedName}' already exists.");
        }

        var entity = new PosApplication
        {
            AppName = normalizedName,
            AppCode = normalizedCode,
            Description = dto.Description?.Trim(),
            DefaultCurrencyCode = string.IsNullOrWhiteSpace(dto.DefaultCurrencyCode) ? "INR" : dto.DefaultCurrencyCode.Trim().ToUpperInvariant(),
            DefaultTimeZone = string.IsNullOrWhiteSpace(dto.DefaultTimeZone) ? "Asia/Kolkata" : dto.DefaultTimeZone.Trim(),
            DefaultGstRate = dto.DefaultGstRate,
            IsActive = true,
            CreatedAtUtc = _dateTimeService.UtcNow
        };

        await _appRepository.AddAsync(entity, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "CreateApplication",
                nameof(PosApplication),
                entity.Id.ToString(),
                null,
                null,
                null,
                $"{entity.AppName} ({entity.AppCode})",
                cancellationToken);
        }

        return ApiResponse<ApplicationDto>.Ok(new ApplicationDto(
            entity.Id,
            entity.AppName,
            entity.AppCode,
            entity.Description,
            entity.DefaultCurrencyCode,
            entity.DefaultTimeZone,
            entity.DefaultGstRate,
            entity.IsActive,
            0,
            entity.CreatedAtUtc,
            entity.UpdatedAtUtc
        ), "Application created successfully.");
    }

    public async Task<ApiResponse<ApplicationDto>> UpdateApplicationAsync(long id, UpdateApplicationDto dto, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(dto.AppName))
        {
            return ApiResponse<ApplicationDto>.Fail("Application name is required.");
        }

        var app = await _appRepository.GetByIdAsync(id, cancellationToken);
        if (app == null)
        {
            return ApiResponse<ApplicationDto>.Fail("Application not found.");
        }

        var normalizedName = dto.AppName.Trim();
        var duplicate = await _appRepository.Query()
            .AnyAsync(a => a.Id != id && a.AppName.ToLower() == normalizedName.ToLower(), cancellationToken);
        if (duplicate)
        {
            return ApiResponse<ApplicationDto>.Fail($"Another application named '{normalizedName}' already exists.");
        }

        app.AppName = normalizedName;
        app.Description = dto.Description?.Trim();
        app.DefaultCurrencyCode = string.IsNullOrWhiteSpace(dto.DefaultCurrencyCode) ? app.DefaultCurrencyCode : dto.DefaultCurrencyCode.Trim().ToUpperInvariant();
        app.DefaultTimeZone = string.IsNullOrWhiteSpace(dto.DefaultTimeZone) ? app.DefaultTimeZone : dto.DefaultTimeZone.Trim();
        app.DefaultGstRate = dto.DefaultGstRate;
        app.IsActive = dto.IsActive;
        app.UpdatedAtUtc = _dateTimeService.UtcNow;

        _appRepository.Update(app);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "UpdateApplication",
                nameof(PosApplication),
                app.Id.ToString(),
                null,
                null,
                null,
                $"{app.AppName} (Active: {app.IsActive})",
                cancellationToken);
        }

        var count = await _companyRepository.CountAsync(c => c.AppId == id, cancellationToken);
        return ApiResponse<ApplicationDto>.Ok(new ApplicationDto(
            app.Id,
            app.AppName,
            app.AppCode,
            app.Description,
            app.DefaultCurrencyCode,
            app.DefaultTimeZone,
            app.DefaultGstRate,
            app.IsActive,
            count,
            app.CreatedAtUtc,
            app.UpdatedAtUtc
        ), "Application updated successfully.");
    }

    public async Task<ApiResponse<bool>> UpdateApplicationStatusAsync(long id, bool isActive, CancellationToken cancellationToken = default)
    {
        var app = await _appRepository.GetByIdAsync(id, cancellationToken);
        if (app == null)
        {
            return ApiResponse<bool>.Fail("Application not found.");
        }

        app.IsActive = isActive;
        app.UpdatedAtUtc = _dateTimeService.UtcNow;
        _appRepository.Update(app);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                isActive ? "ActivateApplication" : "DeactivateApplication",
                nameof(PosApplication),
                app.Id.ToString(),
                null,
                null,
                (!isActive).ToString(),
                isActive.ToString(),
                cancellationToken);
        }

        return ApiResponse<bool>.Ok(true, $"Application {(isActive ? "activated" : "deactivated")} successfully.");
    }
}
