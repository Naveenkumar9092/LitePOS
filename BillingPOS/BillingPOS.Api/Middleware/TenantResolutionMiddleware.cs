using System.Text.Json;
using BillingPOS.Application.DTOs;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using BillingPOS.Infrastructure.Persistence.SQLServer;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace BillingPOS.Api.Middleware;

/// <summary>
/// Enforces strict authenticated TenantId resolution and rejects suspended/inactive
/// tenant tokens immediately (without waiting for JWT expiry).
/// </summary>
public class TenantResolutionMiddleware
{
    private readonly RequestDelegate _next;
    private readonly IMemoryCache? _cache;

    public TenantResolutionMiddleware(RequestDelegate next, IMemoryCache? cache = null)
    {
        _next = next;
        _cache = cache;
    }

    public async Task InvokeAsync(
        HttpContext context,
        ICurrentUserService currentUserService,
        BillingPOSDbContext dbContext,
        BillingPOS.Application.Interfaces.ISubscriptionService? subscriptionService = null)
    {
        var path = context.Request.Path.Value ?? string.Empty;

        // Allow unauthenticated requests and auth session endpoints (login/refresh/logout)
        if (!currentUserService.IsAuthenticated ||
            path.StartsWith("/api/v1/auth", StringComparison.OrdinalIgnoreCase) ||
            path.StartsWith("/api/v1/health", StringComparison.OrdinalIgnoreCase) ||
            path.StartsWith("/api/v1/public", StringComparison.OrdinalIgnoreCase) ||
            path.StartsWith("/api/v1/subscription-plans", StringComparison.OrdinalIgnoreCase))
        {
            await _next(context);
            return;
        }

        // Platform SAdmin is not scoped to a single tenant
        if (currentUserService.IsSAdmin)
        {
            await _next(context);
            return;
        }

        var tenantId = currentUserService.TenantId;
        if (!tenantId.HasValue || tenantId.Value <= 0)
        {
            await WriteForbiddenAsync(context, "Authenticated tenant context is missing or invalid.");
            return;
        }

        var statusSnapshot = await ResolveTenantAccessAsync(tenantId.Value, dbContext, context.RequestAborted);
        if (statusSnapshot == null || !statusSnapshot.IsActive || statusSnapshot.Status == TenantStatus.Suspended)
        {
            await WriteForbiddenAsync(context, "Your tenant account is inactive or suspended. Please contact ListPos support.");
            return;
        }

        // Subscription expiry & grace enforcement: allow read-only GETs and subscription renewal endpoints,
        // while blocking transactional writes when expired/cancelled past grace window.
        var isSubscriptionRoute = path.StartsWith("/api/v1/subscriptions", StringComparison.OrdinalIgnoreCase);
        var isWriteMethod = HttpMethods.IsPost(context.Request.Method) ||
                            HttpMethods.IsPut(context.Request.Method) ||
                            HttpMethods.IsPatch(context.Request.Method) ||
                            HttpMethods.IsDelete(context.Request.Method);

        if (subscriptionService != null && !isSubscriptionRoute && isWriteMethod)
        {
            var entitlements = await subscriptionService.GetEntitlementsAsync(tenantId.Value, context.RequestAborted);
            if (entitlements.HasSubscription && !entitlements.CanWriteData)
            {
                await WriteForbiddenAsync(context, "Your subscription has expired. Please renew or upgrade your plan to continue.");
                return;
            }
        }

        await _next(context);
    }

    private async Task<TenantStatusCacheEntry?> ResolveTenantAccessAsync(
        long tenantId,
        BillingPOSDbContext dbContext,
        CancellationToken cancellationToken)
    {
        var cacheKey = $"tenant_status_{tenantId}";
        if (_cache != null && _cache.TryGetValue(cacheKey, out TenantStatusCacheEntry? cached) && cached != null)
        {
            return cached;
        }

        var company = await dbContext.Companies
            .AsNoTracking()
            .Where(c => c.Id == tenantId)
            .Select(c => new TenantStatusCacheEntry(c.IsActive, c.TenantStatus))
            .FirstOrDefaultAsync(cancellationToken);

        if (company != null && _cache != null)
        {
            _cache.Set(cacheKey, company, TimeSpan.FromSeconds(15));
        }
        return company;
    }

    public static void InvalidateTenantCache(IMemoryCache? cache, long tenantId)
    {
        cache?.Remove($"tenant_status_{tenantId}");
    }

    private static async Task WriteForbiddenAsync(HttpContext context, string message)
    {
        context.Response.StatusCode = StatusCodes.Status403Forbidden;
        context.Response.ContentType = "application/json";
        var payload = JsonSerializer.Serialize(
            ApiResponse.FailureResult(message),
            new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase });
        await context.Response.WriteAsync(payload);
    }

    private sealed record TenantStatusCacheEntry(bool IsActive, TenantStatus Status);
}
