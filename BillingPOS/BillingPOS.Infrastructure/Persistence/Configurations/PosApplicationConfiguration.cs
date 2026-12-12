using BillingPOS.Domain.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace BillingPOS.Infrastructure.Persistence.Configurations;

public class PosApplicationConfiguration : IEntityTypeConfiguration<PosApplication>
{
    public void Configure(EntityTypeBuilder<PosApplication> builder)
    {
        builder.ToTable("Applications");

        builder.HasKey(a => a.Id);
        builder.Property(a => a.Id).ValueGeneratedOnAdd();

        builder.Property(a => a.AppName)
            .IsRequired()
            .HasMaxLength(100);

        builder.Property(a => a.AppCode)
            .IsRequired()
            .HasMaxLength(50);

        builder.HasIndex(a => a.AppCode)
            .IsUnique();

        builder.Property(a => a.Description)
            .HasMaxLength(500);

        builder.Property(a => a.DefaultCurrencyCode)
            .IsRequired()
            .HasMaxLength(10);

        builder.Property(a => a.DefaultTimeZone)
            .IsRequired()
            .HasMaxLength(100);

        builder.Property(a => a.DefaultGstRate)
            .HasPrecision(5, 2);
    }
}
