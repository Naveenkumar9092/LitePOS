using System.Collections.Concurrent;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;

namespace BillingPOS.Application.Services;

/// <summary>
/// Thread-safe, zero-allocation-friendly in-memory API telemetry tracker.
/// Records request counts, error counts, response times, and endpoint stats
/// without storing sensitive headers, tokens, or payloads.
/// </summary>
public class ApiTelemetryTracker : IApiTelemetryTracker
{
    private long _totalRequests;
    private long _failedRequests;
    private long _totalElapsedMs;

    private sealed class EndpointCounter
    {
        public string Method { get; init; } = string.Empty;
        public string Path { get; init; } = string.Empty;
        public long RequestCount;
        public long FailedCount;
        public long TotalElapsedMs;
        public int LastStatusCode;
        public DateTime LastCalledAtUtc;
    }

    private readonly ConcurrentDictionary<string, EndpointCounter> _endpoints = new();
    private readonly ConcurrentQueue<HttpErrorDetailDto> _recentErrors = new();

    public void RecordRequest(string method, string path, int statusCode, long elapsedMs)
    {
        Interlocked.Increment(ref _totalRequests);
        Interlocked.Add(ref _totalElapsedMs, elapsedMs);

        var isFailure = statusCode >= 400;
        if (isFailure)
        {
            Interlocked.Increment(ref _failedRequests);
            _recentErrors.Enqueue(new HttpErrorDetailDto(method, path, statusCode, elapsedMs, DateTime.UtcNow));
            while (_recentErrors.Count > 25 && _recentErrors.TryDequeue(out _)) { }
        }

        var key = $"{method}:{path}";
        var counter = _endpoints.GetOrAdd(key, _ => new EndpointCounter { Method = method, Path = path });
        Interlocked.Increment(ref counter.RequestCount);
        if (isFailure) Interlocked.Increment(ref counter.FailedCount);
        Interlocked.Add(ref counter.TotalElapsedMs, elapsedMs);
        counter.LastStatusCode = statusCode;
        counter.LastCalledAtUtc = DateTime.UtcNow;
    }

    public ApiMonitoringDto GetSnapshot()
    {
        var total = Interlocked.Read(ref _totalRequests);
        var failed = Interlocked.Read(ref _failedRequests);
        var elapsed = Interlocked.Read(ref _totalElapsedMs);
        var avg = total > 0 ? Math.Round((double)elapsed / total, 2) : 0.0;

        var endpointList = _endpoints.Values
            .Select(e =>
            {
                var count = Interlocked.Read(ref e.RequestCount);
                var err = Interlocked.Read(ref e.FailedCount);
                var ms = Interlocked.Read(ref e.TotalElapsedMs);
                return new EndpointMetricDto(
                    e.Method,
                    e.Path,
                    count,
                    err,
                    count > 0 ? Math.Round((double)ms / count, 2) : 0.0,
                    e.LastStatusCode,
                    e.LastCalledAtUtc);
            })
            .OrderByDescending(e => e.RequestCount)
            .Take(20)
            .ToList();

        var errors = _recentErrors.ToArray().Reverse().ToList();
        return new ApiMonitoringDto(total, failed, avg, endpointList, errors);
    }
}
