namespace BillingPOS.Domain.Enums;

public enum TenantStatus
{
    Active = 1,
    TrialActive = 2,
    PaymentPending = 3,
    RenewalDue = 4,
    Expired = 5,
    Suspended = 6,
    Cancelled = 7
}

public enum SubscriptionPlanType
{
    FreeTrial = 1,
    Monthly = 2,
    Yearly = 3,
    Custom = 4
}

public enum SubscriptionBillingCycle
{
    Trial = 1,
    Monthly = 2,
    Yearly = 3,
    Custom = 4
}

public enum SubscriptionInvoiceStatus
{
    Draft = 1,
    Issued = 2,
    Paid = 3,
    Void = 4,
    Failed = 5
}

public enum SaasPaymentStatus
{
    Initiated = 1,
    Succeeded = 2,
    Failed = 3,
    Refunded = 4
}

public enum SaasGatewayProvider
{
    Sandbox = 1,
    Razorpay = 2,
    Stripe = 3,
    Manual = 4
}
