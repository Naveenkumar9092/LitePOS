namespace BillingPOS.Application.Interfaces;

public record BackgroundJobStatusSnapshot(
    string Status,
    DateTime? LastRunUtc,
    string? LastError
);

public interface IBackgroundJobStatusTracker
{
    void RecordRun(string jobName, bool success, string? error = null);
    BackgroundJobStatusSnapshot GetSnapshot();
}

public class BackgroundJobStatusTracker : IBackgroundJobStatusTracker
{
    private readonly object _lock = new();
    private DateTime? _lastRunUtc;
    private bool _lastSuccess = true;
    private string? _lastError;

    public void RecordRun(string jobName, bool success, string? error = null)
    {
        lock (_lock)
        {
            _lastRunUtc = DateTime.UtcNow;
            _lastSuccess = success;
            _lastError = error;
        }
    }

    public BackgroundJobStatusSnapshot GetSnapshot()
    {
        lock (_lock)
        {
            if (_lastRunUtc == null)
            {
                return new BackgroundJobStatusSnapshot("Starting", null, null);
            }
            var status = _lastSuccess
                ? $"Operational (Last run {_lastRunUtc:HH:mm:ss} UTC)"
                : $"Degraded ({_lastError ?? "Check logs"})";
            return new BackgroundJobStatusSnapshot(status, _lastRunUtc, _lastError);
        }
    }
}
