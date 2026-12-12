using System.ComponentModel.DataAnnotations.Schema;
using BillingPOS.Domain.Enums;

namespace BillingPOS.Domain.Entities;

public class Company : AuditableEntity<long>
{
    public long AppId { get; set; } = 1;
    public string CompanyName { get; set; } = string.Empty;
    public string? LegalName { get; set; }
    public BusinessType BusinessType { get; set; } = BusinessType.Cafe;
    public string? GSTIN { get; set; }
    public string? PAN { get; set; }
    public string Email { get; set; } = string.Empty;
    public string MobileNumber { get; set; } = string.Empty;
    public string? Website { get; set; }
    public string? LogoStorageKey { get; set; }

    // SaaS Tenant Lifecycle Metadata (1 Company = 1 Tenant)
    public string? TenantCode { get; set; }
    public TenantStatus TenantStatus { get; set; } = TenantStatus.Active;
    public long? OwnerUserId { get; set; }
    public DateTime? TrialEndsAtUtc { get; set; }
    public string? OnboardingStateJson { get; set; }

    // Navigation properties - Tenant Shop (1:1 primary shop) & Users
    public virtual PosApplication? Application { get; set; }
    public virtual ICollection<Shop> Shops { get; set; } = new List<Shop>();
    public virtual ICollection<User> Users { get; set; } = new List<User>();

    [NotMapped]
    public Shop? Shop => Shops.FirstOrDefault(s => s.IsActive) ?? Shops.FirstOrDefault();
}

