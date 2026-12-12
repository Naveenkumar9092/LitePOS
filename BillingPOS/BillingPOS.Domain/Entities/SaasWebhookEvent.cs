using BillingPOS.Domain.Enums;

namespace BillingPOS.Domain.Entities;

public class SaasWebhookEvent : BaseEntity<long>
{
    public SaasGatewayProvider Provider { get; set; }
    public string EventId { get; set; } = string.Empty;
    public string EventType { get; set; } = string.Empty;
    public bool SignatureVerified { get; set; }
    public string PayloadHash { get; set; } = string.Empty;
    public string ProcessedStatus { get; set; } = "Processed";
    public DateTime ProcessedAtUtc { get; set; }
    public string? ErrorMessage { get; set; }
}
