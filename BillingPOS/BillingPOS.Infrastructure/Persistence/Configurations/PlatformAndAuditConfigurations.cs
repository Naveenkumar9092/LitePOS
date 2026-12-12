using BillingPOS.Domain.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace BillingPOS.Infrastructure.Persistence.Configurations;

public class PrinterConfigurationEntityConfiguration : IEntityTypeConfiguration<PrinterConfiguration>
{
    public void Configure(EntityTypeBuilder<PrinterConfiguration> builder)
    {
        builder.ToTable("PrinterConfigurations");
        builder.HasKey(p => p.Id);

        builder.Property(p => p.PrinterName).IsRequired().HasMaxLength(100);
        builder.Property(p => p.IpAddress).HasMaxLength(50);
        builder.Property(p => p.UsbDeviceName).HasMaxLength(100);
        builder.Property(p => p.BluetoothMacAddress).HasMaxLength(50);
        builder.Property(p => p.HeaderCustomText).HasMaxLength(300);
        builder.Property(p => p.FooterCustomText).HasMaxLength(300);

        builder.HasIndex(p => new { p.CompanyId, p.ShopId });
    }
}

public class ShopPreferenceEntityConfiguration : IEntityTypeConfiguration<ShopPreference>
{
    public void Configure(EntityTypeBuilder<ShopPreference> builder)
    {
        builder.ToTable("ShopPreferences");
        builder.HasKey(p => p.Id);

        builder.Property(p => p.DefaultGstRate).HasPrecision(5, 2);
        builder.Property(p => p.ReceiptHeaderCustom).HasMaxLength(300);
        builder.Property(p => p.ReceiptFooterCustom).HasMaxLength(300);
        builder.Property(p => p.BackupDirectoryPath).HasMaxLength(500);
        builder.Property(p => p.AppVersion).HasMaxLength(30);

        builder.HasIndex(p => new { p.CompanyId, p.ShopId });
    }
}

public class NotificationAuditLogEntityConfiguration : IEntityTypeConfiguration<NotificationAuditLog>
{
    public void Configure(EntityTypeBuilder<NotificationAuditLog> builder)
    {
        builder.ToTable("NotificationAuditLogs");
        builder.HasKey(n => n.Id);

        builder.Property(n => n.InvoiceNumber).IsRequired().HasMaxLength(50);
        builder.Property(n => n.Recipient).IsRequired().HasMaxLength(150);
        builder.Property(n => n.Subject).HasMaxLength(250);
        builder.Property(n => n.ExternalReferenceId).HasMaxLength(100);
        builder.Property(n => n.FailureReason).HasMaxLength(500);

        builder.HasIndex(n => n.CompanyId);
        builder.HasIndex(n => n.InvoiceId);
        builder.HasIndex(n => n.SentAtUtc);
    }
}

public class PlatformAuditLogEntityConfiguration : IEntityTypeConfiguration<PlatformAuditLog>
{
    public void Configure(EntityTypeBuilder<PlatformAuditLog> builder)
    {
        builder.ToTable("PlatformAuditLogs");
        builder.HasKey(a => a.Id);

        builder.Property(a => a.ActorUsername).IsRequired().HasMaxLength(100);
        builder.Property(a => a.ActorRole).IsRequired().HasMaxLength(50);
        builder.Property(a => a.Action).IsRequired().HasMaxLength(100);
        builder.Property(a => a.TargetEntity).IsRequired().HasMaxLength(100);
        builder.Property(a => a.TargetId).HasMaxLength(100);

        builder.HasIndex(a => a.CompanyId);
        builder.HasIndex(a => a.ShopId);
        builder.HasIndex(a => a.OccurredAtUtc);
    }
}

public class SyncAuditLogEntityConfiguration : IEntityTypeConfiguration<SyncAuditLog>
{
    public void Configure(EntityTypeBuilder<SyncAuditLog> builder)
    {
        builder.ToTable("SyncAuditLogs");
        builder.HasKey(s => s.Id);

        builder.Property(s => s.DeviceId).IsRequired().HasMaxLength(50);
        builder.Property(s => s.SyncType).IsRequired().HasMaxLength(20);

        builder.HasIndex(s => s.CompanyId);
        builder.HasIndex(s => s.DeviceId);
        builder.HasIndex(s => s.StartedAtUtc);
    }
}
