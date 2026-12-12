using System.Diagnostics;
using BillingPOS.Application.Interfaces;

namespace BillingPOS.Api.Middleware;

public class RequestLoggingMiddleware
{
    private readonly RequestDelegate _next;
    private readonly ILogger<RequestLoggingMiddleware> _logger;
    private readonly IApiTelemetryTracker _telemetryTracker;

    public RequestLoggingMiddleware(
        RequestDelegate next,
        ILogger<RequestLoggingMiddleware> logger,
        IApiTelemetryTracker telemetryTracker)
    {
        _next = next;
        _logger = logger;
        _telemetryTracker = telemetryTracker;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        var stopwatch = Stopwatch.StartNew();
        var request = context.Request;

        _logger.LogInformation("HTTP {Method} {Path} initiated from {RemoteIp}",
            request.Method,
            request.Path,
            context.Connection.RemoteIpAddress);

        try
        {
            await _next(context);
        }
        finally
        {
            stopwatch.Stop();
            var statusCode = context.Response.StatusCode;
            _telemetryTracker.RecordRequest(
                request.Method,
                request.Path.Value ?? "/",
                statusCode,
                stopwatch.ElapsedMilliseconds);

            _logger.LogInformation("HTTP {Method} {Path} completed with status {StatusCode} in {ElapsedMs}ms",
                request.Method,
                request.Path,
                statusCode,
                stopwatch.ElapsedMilliseconds);
        }
    }
}

