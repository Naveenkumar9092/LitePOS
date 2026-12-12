namespace BillingPOS.Domain.Entities;

/// <summary>
/// Top-level Application entity in the hierarchy: Application -> Company -> Branch (Shop).
/// </summary>
public class PosApplication : AuditableEntity<long>
{
    public string AppName { get; set; } = "LitePOS";
    public string AppCode { get; set; } = "LITEPOS";
    public string? Description { get; set; }
    public string DefaultCurrencyCode { get; set; } = "INR";
    public string DefaultTimeZone { get; set; } = "India Standard Time";
    public decimal DefaultGstRate { get; set; } = 5.0m;

    // Navigation properties
    public virtual ICollection<Company> Companies { get; set; } = new List<Company>();
}
