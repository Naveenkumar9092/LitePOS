using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface IPlatformConfigService
{
    Task<ApiResponse<PlatformCommunicationConfigDto>> GetCommunicationConfigAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<PlatformCommunicationConfigDto>> UpdateCommunicationConfigAsync(UpdatePlatformCommunicationConfigDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<TestPlatformCommunicationResultDto>> SendTestCommunicationAsync(TestPlatformCommunicationDto dto, CancellationToken cancellationToken = default);
    Task<ResolvedPlatformCommunicationSettings> ResolveEffectiveSettingsAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<TestPlatformCommunicationResultDto>> SendOtpMessageAsync(
        string email,
        string mobileNumber,
        string otp,
        int expiryMinutes,
        string? primaryChannelOverride = null,
        CancellationToken cancellationToken = default);
}
