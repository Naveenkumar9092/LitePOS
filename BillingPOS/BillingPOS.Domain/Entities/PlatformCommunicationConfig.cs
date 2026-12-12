namespace BillingPOS.Domain.Entities;

public class PlatformCommunicationConfig : AuditableEntity<long>
{
    // Email / SMTP
    public bool EmailEnabled { get; set; }
    public string? SmtpHost { get; set; }
    public int SmtpPort { get; set; } = 587;
    public bool SmtpUseSsl { get; set; } = true;
    public string? SmtpUsername { get; set; }
    public string? SmtpPassword { get; set; }
    public string? SmtpFromEmail { get; set; }
    public string? SmtpFromName { get; set; } = "ListPos";

    // SMS Gateway
    public bool SmsEnabled { get; set; }
    public string SmsProvider { get; set; } = "GenericHttp";
    public string? SmsApiUrl { get; set; }
    public string? SmsApiKey { get; set; }
    public string? SmsAuthToken { get; set; }
    public string? SmsSenderId { get; set; }
    public string? SmsTemplateId { get; set; }

    // WhatsApp Business API
    public bool WhatsAppEnabled { get; set; }
    public string WhatsAppProvider { get; set; } = "MetaCloud";
    public string? WhatsAppApiUrl { get; set; }
    public string? WhatsAppAccessToken { get; set; }
    public string? WhatsAppPhoneNumberId { get; set; }
    public string? WhatsAppOtpTemplateName { get; set; }

    // OTP Policy & Routing
    public string OtpPrimaryChannel { get; set; } = "Email"; // Email, Sms, WhatsApp, AllEnabled
    public bool OtpFallbackToEmail { get; set; } = true;
    public int OtpLength { get; set; } = 6;
    public int OtpExpiryMinutes { get; set; } = 10;
    public int OtpMaxAttempts { get; set; } = 5;
    public string OtpSubjectTemplate { get; set; } = "Your ListPos Verification Code";

    // SaaS Payment Gateway (Razorpay)
    public bool RazorpayEnabled { get; set; }
    public string? RazorpayKeyId { get; set; }
    public string? RazorpayKeySecret { get; set; }
    public string? RazorpayWebhookSecret { get; set; }
}
