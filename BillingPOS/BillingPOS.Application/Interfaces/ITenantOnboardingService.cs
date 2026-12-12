using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface ITenantOnboardingService
{
    Task<ApiResponse<SendRegistrationOtpResultDto>> SendRegistrationOtpAsync(
        SendRegistrationOtpDto dto,
        CancellationToken cancellationToken = default);

    Task<ApiResponse<PublicRegisterResponseDto>> RegisterTenantAsync(
        PublicRegisterTenantDto dto,
        CancellationToken cancellationToken = default);

    Task<ApiResponse<OnboardingChecklistDto>> GetOnboardingChecklistAsync(
        CancellationToken cancellationToken = default);

    Task<ApiResponse> SubmitContactInquiryAsync(
        PublicContactInquiryDto dto,
        CancellationToken cancellationToken = default);
}
