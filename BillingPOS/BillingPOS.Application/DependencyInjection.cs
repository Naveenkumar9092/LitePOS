using BillingPOS.Application.Interfaces;
using BillingPOS.Application.Services;
using FluentValidation;
using Microsoft.Extensions.DependencyInjection;

namespace BillingPOS.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplicationServices(this IServiceCollection services)
    {
        services.AddMemoryCache();
        services.AddValidatorsFromAssembly(typeof(DependencyInjection).Assembly);
        services.AddScoped<IHealthCheckService, HealthCheckService>();
        services.AddScoped<IApplicationService, ApplicationService>();
        services.AddScoped<ICompanyService, CompanyService>();
        services.AddScoped<IBranchService, BranchService>();
        services.AddSingleton<IApiTelemetryTracker, ApiTelemetryTracker>();
        services.AddSingleton<IBackgroundJobStatusTracker, BackgroundJobStatusTracker>();
        services.AddScoped<ISAdminMonitoringService, SAdminMonitoringService>();
        services.AddSingleton<IPasswordHasher, PasswordHasher>();
        services.AddScoped<IAuthService, AuthService>();
        services.AddScoped<IUserService, UserService>();
        services.AddScoped<IDashboardService, DashboardService>();
        services.AddScoped<IProductService, ProductService>();
        services.AddScoped<ICategoryService, CategoryService>();
        services.AddScoped<IBillingService, BillingService>();
        services.AddScoped<IOrderService, OrderService>();
        services.AddScoped<IPaymentService, PaymentService>();
        services.AddScoped<IGstService, GstService>();
        services.AddScoped<ICustomerService, CustomerService>();
        services.AddScoped<IReportService, ReportService>();
        services.AddScoped<ISyncService, SyncService>();
        services.AddScoped<IHardwareService, HardwareService>();
        services.AddScoped<ISubscriptionService, SubscriptionService>();
        services.AddScoped<ISaasPaymentService, SaasPaymentService>();
        services.AddScoped<ITenantOnboardingService, TenantOnboardingService>();
        services.AddScoped<ISAdminSaasService, SAdminSaasService>();
        services.AddScoped<IPlatformConfigService, PlatformConfigService>();

        return services;
    }
}

