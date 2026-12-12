using BillingPOS.Domain.Enums;

namespace BillingPOS.Application.DTOs;

public record SendRegistrationOtpDto(
    string Email,
    string MobileNumber);

public record SendRegistrationOtpResultDto(
    bool Sent,
    string DeliveryMode,
    string Message,
    string? SandboxOtpPreview = null);

public record PublicRegisterTenantDto(
    string OwnerName,
    string Email,
    string MobileNumber,
    string Username,
    string Password,
    string ConfirmPassword,
    string ShopName,
    BusinessType BusinessType,
    string AddressLine1,
    string City,
    string State,
    string Pincode,
    string Country = "India",
    string? GSTIN = null,
    long? PlanId = null,
    SubscriptionBillingCycle BillingCycle = SubscriptionBillingCycle.Trial,
    string VerificationCode = "");

public record OnboardingChecklistStepDto(
    string StepKey,
    string Title,
    string Description,
    bool Completed,
    string ActionRoute);

public record OnboardingChecklistDto(
    long CompanyId,
    string CompanyName,
    string? TenantCode,
    int CompletedSteps,
    int TotalSteps,
    int CompletionPercentage,
    List<OnboardingChecklistStepDto> Steps);

public record PublicRegisterResponseDto(
    long CompanyId,
    string TenantCode,
    long ShopId,
    string Username,
    LoginResponseDto AuthSession,
    TenantSubscriptionDto Subscription,
    OnboardingChecklistDto Checklist);

public record PublicContactInquiryDto(
    string Name,
    string Email,
    string? Phone,
    string Subject,
    string Message);
