namespace BillingPOS.Application.DTOs;

public record BranchDto(
    long Id,
    long AppId,
    long CompanyId,
    string ShopName,
    string AddressLine1,
    string? AddressLine2,
    string City,
    string State,
    string Pincode,
    string Country,
    string ContactNumber,
    string Email,
    string TimeZone,
    string CurrencyCode,
    string? InvoiceHeader,
    string? InvoiceFooter,
    bool IsDefault,
    bool IsActive,
    DateTime CreatedAtUtc
);

public record CreateBranchDto(
    string ShopName,
    string AddressLine1,
    string? AddressLine2,
    string City,
    string State,
    string Pincode,
    string? Country,
    string ContactNumber,
    string Email,
    string? TimeZone,
    string? CurrencyCode,
    string? InvoiceHeader,
    string? InvoiceFooter,
    bool IsDefault = false,
    long? CompanyId = null
);

public record UpdateBranchDto(
    string ShopName,
    string AddressLine1,
    string? AddressLine2,
    string City,
    string State,
    string Pincode,
    string? Country,
    string ContactNumber,
    string Email,
    string? TimeZone,
    string? CurrencyCode,
    string? InvoiceHeader,
    string? InvoiceFooter,
    bool IsDefault = false,
    bool IsActive = true
);

/// <summary>
/// Resolved configuration following inheritance:
/// Branch Configuration -> Company Configuration -> Application Default Configuration.
/// </summary>
public record EffectiveConfigurationDto(
    long AppId,
    long CompanyId,
    long BranchId,
    string BranchName,
    string CurrencyCode,
    string TimeZone,
    decimal DefaultGstRate,
    string? InvoiceHeader,
    string? InvoiceFooter,
    string CurrencySource,
    string TimeZoneSource,
    string GstRateSource
);
