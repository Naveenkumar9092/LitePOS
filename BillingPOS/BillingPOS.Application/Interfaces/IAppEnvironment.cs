namespace BillingPOS.Application.Interfaces;

/// <summary>
/// Exposes runtime environment boundaries safely to application services without
/// leaking development-only diagnostics or sandbox OTP previews in production.
/// </summary>
public interface IAppEnvironment
{
    bool IsDevelopment { get; }
    bool IsProduction { get; }
}
