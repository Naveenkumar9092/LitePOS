namespace BillingPOS.Application.DTOs;

public record LoginRequestDto(
    string Username,
    string Password,
    string? DeviceId = null,
    string? DeviceName = null
);

public record LoginResponseDto(
    string AccessToken,
    string RefreshToken,
    DateTime ExpiresAtUtc,
    UserDto User,
    List<string> Permissions
);

public record RefreshTokenRequestDto(
    string RefreshToken,
    string? DeviceId = null
);

public record LogoutRequestDto(
    string? RefreshToken = null
);

public record ChangePasswordDto(
    string CurrentPassword,
    string NewPassword,
    string ConfirmPassword
);

public record ForgotPasswordDto(
    string UsernameOrEmail
);

public record CheckEmailRequestDto(
    string Email,
    bool SendOtpIfNew = false
);

public record CheckEmailResponseDto(
    bool Exists,
    string Email,
    bool OtpSent,
    int OtpLength,
    string DeliveryMode,
    string Message,
    string? SandboxOtpPreview = null
);

public record VerifyEmailOtpRequestDto(
    string Email,
    string Otp
);

public record QuickSignupRequestDto(
    string Email,
    string Otp,
    string Pin,
    string ShopName,
    string? OwnerName = null,
    string? MobileNumber = null
);

public record ForgotPasswordOtpRequestDto(
    string Email
);

public record ForgotPasswordOtpResultDto(
    bool Sent,
    string DeliveryMode,
    string Message,
    string? SandboxOtpPreview = null,
    int OtpLength = 6
);

public record ResetPasswordWithOtpDto(
    string Email,
    string Otp,
    string NewPinOrPassword,
    string ConfirmPinOrPassword
);

