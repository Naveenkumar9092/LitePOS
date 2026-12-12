namespace BillingPOS.Application.DTOs;

public record ApplicationDto(
    long Id,
    string AppName,
    string AppCode,
    string? Description,
    string DefaultCurrencyCode,
    string DefaultTimeZone,
    decimal DefaultGstRate,
    bool IsActive,
    int CompanyCount,
    DateTime CreatedAtUtc,
    DateTime? UpdatedAtUtc
);

public record CreateApplicationDto(
    string AppName,
    string AppCode,
    string? Description,
    string DefaultCurrencyCode = "INR",
    string DefaultTimeZone = "Asia/Kolkata",
    decimal DefaultGstRate = 5.0m
);

public record UpdateApplicationDto(
    string AppName,
    string? Description,
    string DefaultCurrencyCode,
    string DefaultTimeZone,
    decimal DefaultGstRate,
    bool IsActive
);

public record UpdateApplicationStatusDto(bool IsActive);
