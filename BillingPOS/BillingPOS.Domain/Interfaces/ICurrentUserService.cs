namespace BillingPOS.Domain.Interfaces;

public interface ICurrentUserService
{
    long? AppId { get; }
    long? UserId { get; }
    string? Username { get; }
    string? Role { get; }
    long? ShopId { get; }
    long? CompanyId { get; }
    long? TenantId => CompanyId;
    bool IsSAdmin => string.Equals(Role, "SAdmin", StringComparison.OrdinalIgnoreCase);
    string? DeviceId { get; }
    bool IsAuthenticated { get; }
}

