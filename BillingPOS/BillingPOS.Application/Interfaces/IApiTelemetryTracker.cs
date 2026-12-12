using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface IApiTelemetryTracker
{
    void RecordRequest(string method, string path, int statusCode, long elapsedMs);
    ApiMonitoringDto GetSnapshot();
}
