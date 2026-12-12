using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;

namespace BillingPOS.Infrastructure.Persistence.SQLServer;

public class BillingPOSDbContext : DbContext, IBillingPOSDbContext
{
    private readonly IDateTimeService? _dateTimeService;
    private readonly ICurrentUserService? _currentUserService;

    public BillingPOSDbContext(DbContextOptions<BillingPOSDbContext> options)
        : base(options)
    {
    }

    public BillingPOSDbContext(
        DbContextOptions<BillingPOSDbContext> options,
        IDateTimeService dateTimeService,
        ICurrentUserService currentUserService)
        : base(options)
    {
        _dateTimeService = dateTimeService;
        _currentUserService = currentUserService;
    }

    public DbSet<PosApplication> Applications => Set<PosApplication>();
    public DbSet<Company> Companies => Set<Company>();
    public DbSet<Shop> Shops => Set<Shop>();
    public DbSet<User> Users => Set<User>();
    public DbSet<Role> Roles => Set<Role>();
    public DbSet<Permission> Permissions => Set<Permission>();
    public DbSet<RolePermission> RolePermissions => Set<RolePermission>();
    public DbSet<UserSession> UserSessions => Set<UserSession>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<LoginAuditLog> LoginAuditLogs => Set<LoginAuditLog>();
    public DbSet<Customer> Customers => Set<Customer>();
    public DbSet<Order> Orders => Set<Order>();
    public DbSet<OrderDetail> OrderDetails => Set<OrderDetail>();
    public DbSet<Invoice> Invoices => Set<Invoice>();
    public DbSet<InvoiceItem> InvoiceItems => Set<InvoiceItem>();
    public DbSet<Payment> Payments => Set<Payment>();
    public DbSet<Device> Devices => Set<Device>();
    public DbSet<Category> Categories => Set<Category>();
    public DbSet<Product> Products => Set<Product>();
    public DbSet<CashRegister> CashRegisters => Set<CashRegister>();
    public DbSet<Refund> Refunds => Set<Refund>();
    public DbSet<Tax> Taxes => Set<Tax>();
    public DbSet<HsnSac> HsnSacs => Set<HsnSac>();
    public DbSet<GstConfiguration> GstConfigurations => Set<GstConfiguration>();
    public DbSet<CreditNote> CreditNotes => Set<CreditNote>();
    public DbSet<CreditNoteItem> CreditNoteItems => Set<CreditNoteItem>();
    public DbSet<SyncAuditLog> SyncAuditLogs => Set<SyncAuditLog>();
    public DbSet<PrinterConfiguration> PrinterConfigurations => Set<PrinterConfiguration>();
    public DbSet<NotificationAuditLog> NotificationAuditLogs => Set<NotificationAuditLog>();
    public DbSet<ShopPreference> ShopPreferences => Set<ShopPreference>();
    public DbSet<PlatformAuditLog> PlatformAuditLogs => Set<PlatformAuditLog>();
    public DbSet<SubscriptionPlan> SubscriptionPlans => Set<SubscriptionPlan>();
    public DbSet<TenantSubscription> TenantSubscriptions => Set<TenantSubscription>();
    public DbSet<SubscriptionInvoice> SubscriptionInvoices => Set<SubscriptionInvoice>();
    public DbSet<SaaSPaymentTransaction> SaaSPaymentTransactions => Set<SaaSPaymentTransaction>();
    public DbSet<SaasWebhookEvent> SaasWebhookEvents => Set<SaasWebhookEvent>();
    public DbSet<SupportAccessGrant> SupportAccessGrants => Set<SupportAccessGrant>();
    public DbSet<PlatformCommunicationConfig> PlatformCommunicationConfigs => Set<PlatformCommunicationConfig>();

    public string ProviderName => Database.ProviderName ?? "Unknown";

    public async Task<bool> CanConnectAsync(CancellationToken cancellationToken = default)
    {
        return await Database.CanConnectAsync(cancellationToken);
    }

    public override Task<int> SaveChangesAsync(CancellationToken cancellationToken = default)
    {
        var now = _dateTimeService?.UtcNow ?? DateTime.UtcNow;
        var currentUserId = _currentUserService?.Username ?? "System";

        foreach (var entry in ChangeTracker.Entries<IAuditableEntity>())
        {
            switch (entry.State)
            {
                case EntityState.Added:
                    entry.Entity.CreatedAtUtc = now;
                    entry.Entity.CreatedBy ??= currentUserId;
                    break;

                case EntityState.Modified:
                    entry.Entity.UpdatedAtUtc = now;
                    entry.Entity.UpdatedBy = !string.IsNullOrWhiteSpace(entry.Entity.UpdatedBy) ? entry.Entity.UpdatedBy : currentUserId;
                    break;
            }
        }

        return base.SaveChangesAsync(cancellationToken);
    }

    private bool ShouldFilterTenant =>
        _currentUserService != null &&
        _currentUserService.IsAuthenticated &&
        !_currentUserService.IsSAdmin;

    private long CurrentTenantIdOrInvalid =>
        _currentUserService?.TenantId ?? -1L;

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(BillingPOSDbContext).Assembly);

        // Multi-Tenant Row Isolation: Enforce TenantId filtering globally on all tenant-owned DbSets
        modelBuilder.Entity<Shop>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Category>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Product>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Customer>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Order>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<OrderDetail>().HasQueryFilter(e => !ShouldFilterTenant || e.Order.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Invoice>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<InvoiceItem>().HasQueryFilter(e => !ShouldFilterTenant || e.Invoice.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Payment>().HasQueryFilter(e => !ShouldFilterTenant || e.Invoice.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Refund>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<CashRegister>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Tax>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<HsnSac>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<GstConfiguration>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<CreditNote>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<CreditNoteItem>().HasQueryFilter(e => !ShouldFilterTenant || e.CreditNote.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<PrinterConfiguration>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<ShopPreference>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<NotificationAuditLog>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<SyncAuditLog>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<Device>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<TenantSubscription>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<SubscriptionInvoice>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<SaaSPaymentTransaction>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
        modelBuilder.Entity<SupportAccessGrant>().HasQueryFilter(e => !ShouldFilterTenant || e.CompanyId == CurrentTenantIdOrInvalid);
    }
}

