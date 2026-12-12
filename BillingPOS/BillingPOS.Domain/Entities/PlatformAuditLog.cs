namespace BillingPOS.Domain.Entities;

/// <summary>
/// Append-only administrative & user activity audit log.
/// Never stores passwords, JWT tokens, OTPs, or payment credentials.
/// </summary>
public class PlatformAuditLog : BaseEntity<long>
{
    public long? ActorUserId { get; set; }
    public string ActorUsername { get; set; } = string.Empty;
    public string ActorRole { get; set; } = string.Empty;
    public string Action { get; set; } = string.Empty; // e.g., UserCreated, UserStatusChanged, BranchCreated, CompanyUpdated
    public string TargetEntity { get; set; } = string.Empty;
    public string? TargetId { get; set; }
    public long? CompanyId { get; set; }
    public long? ShopId { get; set; }
    public string? PreviousValues { get; set; }
    public string? UpdatedValues { get; set; }
    public DateTime OccurredAtUtc { get; set; } = DateTime.UtcNow;
}
