using BillingPOS.Domain.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace BillingPOS.Infrastructure.Persistence.Configurations;

public class SaaSPaymentTransactionConfiguration : IEntityTypeConfiguration<SaaSPaymentTransaction>
{
    public void Configure(EntityTypeBuilder<SaaSPaymentTransaction> builder)
    {
        builder.ToTable("SaaSPaymentTransactions");
        builder.HasKey(x => x.Id);

        builder.Property(x => x.GatewayOrderId).IsRequired().HasMaxLength(120);
        builder.Property(x => x.GatewayPaymentId).HasMaxLength(120);
        builder.Property(x => x.GatewaySignature).HasMaxLength(256);
        builder.Property(x => x.IdempotencyKey).IsRequired().HasMaxLength(120);
        builder.Property(x => x.CurrencyCode).IsRequired().HasMaxLength(10).HasDefaultValue("INR");
        builder.Property(x => x.Amount).HasPrecision(18, 2);
        builder.Property(x => x.RefundedAmount).HasPrecision(18, 2);
        builder.Property(x => x.FailureReason).HasMaxLength(500);
        builder.Property(x => x.RefundReference).HasMaxLength(120);

        builder.HasIndex(x => x.IdempotencyKey).IsUnique();
        builder.HasIndex(x => x.GatewayOrderId).IsUnique();
        builder.HasIndex(x => new { x.CompanyId, x.CreatedAtUtc });

        builder.HasOne(x => x.Company)
            .WithMany()
            .HasForeignKey(x => x.CompanyId)
            .OnDelete(DeleteBehavior.Restrict);

        builder.HasOne(x => x.Plan)
            .WithMany()
            .HasForeignKey(x => x.PlanId)
            .OnDelete(DeleteBehavior.Restrict);
    }
}

public class SaasWebhookEventConfiguration : IEntityTypeConfiguration<SaasWebhookEvent>
{
    public void Configure(EntityTypeBuilder<SaasWebhookEvent> builder)
    {
        builder.ToTable("SaasWebhookEvents");
        builder.HasKey(x => x.Id);

        builder.Property(x => x.EventId).IsRequired().HasMaxLength(150);
        builder.Property(x => x.EventType).IsRequired().HasMaxLength(100);
        builder.Property(x => x.PayloadHash).IsRequired().HasMaxLength(128);
        builder.Property(x => x.ProcessedStatus).IsRequired().HasMaxLength(50);
        builder.Property(x => x.ErrorMessage).HasMaxLength(500);

        builder.HasIndex(x => new { x.Provider, x.EventId }).IsUnique();
    }
}

public class SupportAccessGrantConfiguration : IEntityTypeConfiguration<SupportAccessGrant>
{
    public void Configure(EntityTypeBuilder<SupportAccessGrant> builder)
    {
        builder.ToTable("SupportAccessGrants");
        builder.HasKey(x => x.Id);

        builder.Property(x => x.Reason).IsRequired().HasMaxLength(500);
        builder.HasIndex(x => new { x.CompanyId, x.ExpiresAtUtc });

        builder.HasOne(x => x.Company)
            .WithMany()
            .HasForeignKey(x => x.CompanyId)
            .OnDelete(DeleteBehavior.Restrict);
    }
}

public class PlatformCommunicationConfigConfiguration : IEntityTypeConfiguration<PlatformCommunicationConfig>
{
    public void Configure(EntityTypeBuilder<PlatformCommunicationConfig> builder)
    {
        builder.ToTable("PlatformCommunicationConfigs");
        builder.HasKey(x => x.Id);

        builder.Property(x => x.SmtpHost).HasMaxLength(200);
        builder.Property(x => x.SmtpUsername).HasMaxLength(200);
        builder.Property(x => x.SmtpPassword).HasMaxLength(500);
        builder.Property(x => x.SmtpFromEmail).HasMaxLength(200);
        builder.Property(x => x.SmtpFromName).HasMaxLength(120);

        builder.Property(x => x.SmsProvider).IsRequired().HasMaxLength(50).HasDefaultValue("GenericHttp");
        builder.Property(x => x.SmsApiUrl).HasMaxLength(500);
        builder.Property(x => x.SmsApiKey).HasMaxLength(500);
        builder.Property(x => x.SmsAuthToken).HasMaxLength(500);
        builder.Property(x => x.SmsSenderId).HasMaxLength(50);
        builder.Property(x => x.SmsTemplateId).HasMaxLength(100);

        builder.Property(x => x.WhatsAppProvider).IsRequired().HasMaxLength(50).HasDefaultValue("MetaCloud");
        builder.Property(x => x.WhatsAppApiUrl).HasMaxLength(500);
        builder.Property(x => x.WhatsAppAccessToken).HasMaxLength(1000);
        builder.Property(x => x.WhatsAppPhoneNumberId).HasMaxLength(100);
        builder.Property(x => x.WhatsAppOtpTemplateName).HasMaxLength(120);

        builder.Property(x => x.OtpPrimaryChannel).IsRequired().HasMaxLength(30).HasDefaultValue("Email");
        builder.Property(x => x.OtpSubjectTemplate).IsRequired().HasMaxLength(200).HasDefaultValue("Your ListPos Verification Code");

        builder.Property(x => x.RazorpayKeyId).HasMaxLength(120);
        builder.Property(x => x.RazorpayKeySecret).HasMaxLength(500);
        builder.Property(x => x.RazorpayWebhookSecret).HasMaxLength(500);
    }
}
