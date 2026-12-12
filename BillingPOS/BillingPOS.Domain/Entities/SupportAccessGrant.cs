namespace BillingPOS.Domain.Entities;

/// <summary>
/// Explicit, time-boxed support access granted by a Tenant Admin to Platform SAdmin.
/// Prevents unrestricted tenant impersonation and ensures a complete audit trail.
/// </summary>
public class SupportAccessGrant : AuditableEntity<long>
{
    public long CompanyId { get; set; }
    public long GrantedByUserId { get; set; }
    public long? SAdminUserId { get; set; }
    public string Reason { get; set; } = string.Empty;
    public DateTime ExpiresAtUtc { get; set; }
    public DateTime? RevokedAtUtc { get; set; }

    public virtual Company? Company { get; set; }
}
