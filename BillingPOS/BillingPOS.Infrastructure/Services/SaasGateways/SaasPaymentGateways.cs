using System.Security.Cryptography;
using System.Text;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Enums;
using Microsoft.Extensions.Configuration;

namespace BillingPOS.Infrastructure.Services.SaasGateways;

public static class HmacSignatureHelper
{
    public static string ComputeHmacSha256Hex(string payload, string secret)
    {
        var keyBytes = Encoding.UTF8.GetBytes(secret);
        var msgBytes = Encoding.UTF8.GetBytes(payload);
        using var hmac = new HMACSHA256(keyBytes);
        var hash = hmac.ComputeHash(msgBytes);
        return Convert.ToHexString(hash).ToLowerInvariant();
    }

    public static bool ConstantTimeEqualsHex(string expectedHex, string? actualHex)
    {
        if (string.IsNullOrWhiteSpace(actualHex)) return false;
        var expectedBytes = Encoding.UTF8.GetBytes(expectedHex.Trim().ToLowerInvariant());
        var actualBytes = Encoding.UTF8.GetBytes(actualHex.Trim().ToLowerInvariant());
        return expectedBytes.Length == actualBytes.Length &&
               CryptographicOperations.FixedTimeEquals(expectedBytes, actualBytes);
    }
}

public class SandboxSaasPaymentGateway : ISaasPaymentGateway
{
    private readonly IConfiguration _configuration;
    private static readonly string ProcessEphemeralSecret = $"sbx_{Guid.NewGuid():N}";

    public SandboxSaasPaymentGateway(IConfiguration configuration)
    {
        _configuration = configuration;
    }

    public SaasGatewayProvider Provider => SaasGatewayProvider.Sandbox;

    private string ResolveSecret() =>
        _configuration["SaasGateway:SandboxSecret"]
        ?? Environment.GetEnvironmentVariable("SAAS_SANDBOX_SECRET")
        ?? ProcessEphemeralSecret;

    public Task<GatewayOrderResult> CreateOrderAsync(decimal amount, string currency, string receiptRef, CancellationToken cancellationToken = default)
    {
        if (amount <= 0)
        {
            return Task.FromResult(new GatewayOrderResult(false, string.Empty, null, "Payment amount must be positive."));
        }
        var orderId = $"order_sbx_{Guid.NewGuid():N}"[..24];
        return Task.FromResult(new GatewayOrderResult(true, orderId, "sandbox_public_key"));
    }

    public bool VerifyPaymentSignature(string gatewayOrderId, string gatewayPaymentId, string signature)
    {
        var expected = HmacSignatureHelper.ComputeHmacSha256Hex($"{gatewayOrderId}|{gatewayPaymentId}", ResolveSecret());
        return HmacSignatureHelper.ConstantTimeEqualsHex(expected, signature);
    }

    public bool VerifyWebhookSignature(string rawPayload, string signatureHeader)
    {
        var expected = HmacSignatureHelper.ComputeHmacSha256Hex(rawPayload, ResolveSecret());
        return HmacSignatureHelper.ConstantTimeEqualsHex(expected, signatureHeader);
    }

    public Task<GatewayRefundResult> RefundPaymentAsync(string gatewayPaymentId, decimal amount, string reason, CancellationToken cancellationToken = default)
    {
        var refId = $"rfnd_sbx_{Guid.NewGuid():N}"[..20];
        return Task.FromResult(new GatewayRefundResult(true, refId));
    }
}

public class RazorpaySaasPaymentGateway : ISaasPaymentGateway
{
    private readonly IConfiguration _configuration;
    private readonly IPlatformConfigService? _platformConfigService;

    public RazorpaySaasPaymentGateway(IConfiguration configuration, IPlatformConfigService? platformConfigService = null)
    {
        _configuration = configuration;
        _platformConfigService = platformConfigService;
    }

    public SaasGatewayProvider Provider => SaasGatewayProvider.Razorpay;

    private (string? keyId, string? keySecret, string? webhookSecret) ResolveKeysSync()
    {
        var dbSettings = _platformConfigService?.ResolveEffectiveSettingsAsync().GetAwaiter().GetResult();
        var keyId = !string.IsNullOrWhiteSpace(dbSettings?.RazorpayKeyId)
            ? dbSettings.RazorpayKeyId
            : (_configuration["SaasGateway:Razorpay:KeyId"] ?? Environment.GetEnvironmentVariable("SAAS_RAZORPAY_KEY_ID"));
        var keySecret = !string.IsNullOrWhiteSpace(dbSettings?.RazorpayKeySecret)
            ? dbSettings.RazorpayKeySecret
            : (_configuration["SaasGateway:Razorpay:KeySecret"] ?? Environment.GetEnvironmentVariable("SAAS_RAZORPAY_KEY_SECRET"));
        var webhookSecret = !string.IsNullOrWhiteSpace(dbSettings?.RazorpayWebhookSecret)
            ? dbSettings.RazorpayWebhookSecret
            : (_configuration["SaasGateway:Razorpay:WebhookSecret"] ?? Environment.GetEnvironmentVariable("SAAS_RAZORPAY_WEBHOOK_SECRET"));
        return (keyId, keySecret, webhookSecret);
    }

    private string? KeyId => ResolveKeysSync().keyId;
    private string? KeySecret => ResolveKeysSync().keySecret;
    private string? WebhookSecret => ResolveKeysSync().webhookSecret;

    public async Task<GatewayOrderResult> CreateOrderAsync(decimal amount, string currency, string receiptRef, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(KeyId) || string.IsNullOrWhiteSpace(KeySecret))
        {
            return new GatewayOrderResult(false, string.Empty, null, "Razorpay credentials are not configured (SAAS_RAZORPAY_KEY_ID / SAAS_RAZORPAY_KEY_SECRET).");
        }

        using var http = new HttpClient();
        var authBytes = Encoding.ASCII.GetBytes($"{KeyId}:{KeySecret}");
        http.DefaultRequestHeaders.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Basic", Convert.ToBase64String(authBytes));

        var payload = System.Text.Json.JsonSerializer.Serialize(new
        {
            amount = (long)Math.Round(amount * 100m, MidpointRounding.AwayFromZero),
            currency = string.IsNullOrWhiteSpace(currency) ? "INR" : currency.ToUpperInvariant(),
            receipt = receiptRef
        });

        using var content = new StringContent(payload, Encoding.UTF8, "application/json");
        using var resp = await http.PostAsync("https://api.razorpay.com/v1/orders", content, cancellationToken);
        var body = await resp.Content.ReadAsStringAsync(cancellationToken);
        if (!resp.IsSuccessStatusCode)
        {
            return new GatewayOrderResult(false, string.Empty, KeyId, $"Razorpay order creation failed ({(int)resp.StatusCode}).");
        }

        using var doc = System.Text.Json.JsonDocument.Parse(body);
        var orderId = doc.RootElement.TryGetProperty("id", out var idEl) ? idEl.GetString() ?? string.Empty : string.Empty;
        return string.IsNullOrWhiteSpace(orderId)
            ? new GatewayOrderResult(false, string.Empty, KeyId, "Razorpay response omitted order id.")
            : new GatewayOrderResult(true, orderId, KeyId);
    }

    public bool VerifyPaymentSignature(string gatewayOrderId, string gatewayPaymentId, string signature)
    {
        if (string.IsNullOrWhiteSpace(KeySecret)) return false;
        var expected = HmacSignatureHelper.ComputeHmacSha256Hex($"{gatewayOrderId}|{gatewayPaymentId}", KeySecret);
        return HmacSignatureHelper.ConstantTimeEqualsHex(expected, signature);
    }

    public bool VerifyWebhookSignature(string rawPayload, string signatureHeader)
    {
        var secret = !string.IsNullOrWhiteSpace(WebhookSecret) ? WebhookSecret : KeySecret;
        if (string.IsNullOrWhiteSpace(secret)) return false;
        var expected = HmacSignatureHelper.ComputeHmacSha256Hex(rawPayload, secret);
        return HmacSignatureHelper.ConstantTimeEqualsHex(expected, signatureHeader);
    }

    public Task<GatewayRefundResult> RefundPaymentAsync(string gatewayPaymentId, decimal amount, string reason, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(KeyId) || string.IsNullOrWhiteSpace(KeySecret))
        {
            return Task.FromResult(new GatewayRefundResult(false, null, "Razorpay credentials are not configured."));
        }
        return Task.FromResult(new GatewayRefundResult(false, null, "Use live Razorpay refunds API with configured merchant key in production."));
    }
}
