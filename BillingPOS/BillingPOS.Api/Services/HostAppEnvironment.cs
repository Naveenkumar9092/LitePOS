using BillingPOS.Application.Interfaces;

namespace BillingPOS.Api.Services;

public class HostAppEnvironment : IAppEnvironment
{
    private readonly IWebHostEnvironment _env;

    public HostAppEnvironment(IWebHostEnvironment env)
    {
        _env = env;
    }

    public bool IsDevelopment => _env.IsDevelopment();
    public bool IsProduction => _env.IsProduction();
}
