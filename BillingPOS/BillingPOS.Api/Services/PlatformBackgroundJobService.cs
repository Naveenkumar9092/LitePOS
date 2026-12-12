using BillingPOS.Application.Interfaces;

namespace BillingPOS.Api.Services;

public class PlatformBackgroundJobService : BackgroundService
{
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly IBackgroundJobStatusTracker _jobTracker;
    private readonly ILogger<PlatformBackgroundJobService> _logger;

    public PlatformBackgroundJobService(
        IServiceScopeFactory scopeFactory,
        IBackgroundJobStatusTracker jobTracker,
        ILogger<PlatformBackgroundJobService> logger)
    {
        _scopeFactory = scopeFactory;
        _jobTracker = jobTracker;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var scope = _scopeFactory.CreateScope();
                var healthService = scope.ServiceProvider.GetRequiredService<IHealthCheckService>();
                var health = await healthService.GetHealthStatusAsync(stoppingToken);

                if (string.Equals(Environment.GetEnvironmentVariable("ENABLE_SCHEDULED_BACKUP"), "true", StringComparison.OrdinalIgnoreCase))
                {
                    var notificationService = scope.ServiceProvider.GetRequiredService<INotificationService>();
                    await notificationService.CreateDatabaseBackupAsync(stoppingToken);
                }

                _jobTracker.RecordRun(
                    "PlatformHealthAndMaintenance",
                    health.DatabaseConnected,
                    health.DatabaseConnected ? null : "Database connectivity check failed");

                var subscriptionService = scope.ServiceProvider.GetService<ISubscriptionService>();
                if (subscriptionService != null)
                {
                    await subscriptionService.ProcessLifecycleAndRemindersAsync(stoppingToken);
                    _jobTracker.RecordRun("SubscriptionLifecycleAndReminders", true, null);
                }
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                _logger.LogError(ex, "Error in PlatformBackgroundJobService cycle.");
                _jobTracker.RecordRun("PlatformHealthAndMaintenance", false, ex.Message);
            }

            try
            {
                await Task.Delay(TimeSpan.FromMinutes(5), stoppingToken);
            }
            catch (OperationCanceledException)
            {
                break;
            }
        }
    }
}
