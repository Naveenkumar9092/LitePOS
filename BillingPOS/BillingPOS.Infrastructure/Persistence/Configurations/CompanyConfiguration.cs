using BillingPOS.Domain.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace BillingPOS.Infrastructure.Persistence.Configurations;

public class CompanyConfiguration : IEntityTypeConfiguration<Company>
{
    public void Configure(EntityTypeBuilder<Company> builder)
    {
        builder.ToTable("Companies");

        builder.HasKey(c => c.Id);
        builder.Property(c => c.Id).ValueGeneratedOnAdd();

        builder.Property(c => c.CompanyName)
            .IsRequired()
            .HasMaxLength(150);

        builder.Property(c => c.LegalName)
            .HasMaxLength(200);

        builder.Property(c => c.BusinessType)
            .IsRequired();

        builder.Property(c => c.GSTIN)
            .HasMaxLength(15);

        builder.Property(c => c.PAN)
            .HasMaxLength(10);

        builder.Property(c => c.Email)
            .IsRequired()
            .HasMaxLength(100);

        builder.Property(c => c.MobileNumber)
            .IsRequired()
            .HasMaxLength(20);

        builder.Property(c => c.Website)
            .HasMaxLength(150);

        builder.Property(c => c.LogoStorageKey)
            .HasMaxLength(255);

        builder.Property(c => c.TenantCode)
            .HasMaxLength(32);

        builder.Property(c => c.TenantStatus)
            .IsRequired();

        builder.Property(c => c.OnboardingStateJson)
            .HasMaxLength(4000);

        builder.HasIndex(c => c.TenantCode)
            .IsUnique();

        builder.Property(c => c.CreatedBy)
            .HasMaxLength(100);

        builder.Property(c => c.UpdatedBy)
            .HasMaxLength(100);

        // Many-to-one relationship between Application and Company
        builder.HasOne(c => c.Application)
            .WithMany(a => a.Companies)
            .HasForeignKey(c => c.AppId)
            .OnDelete(DeleteBehavior.Restrict);

        // One-to-many relationship between Company and Shops (Branches)
        builder.HasMany(c => c.Shops)
            .WithOne(s => s.Company)
            .HasForeignKey(s => s.CompanyId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}

