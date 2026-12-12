using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;

namespace BillingPOS.Application.Services;

public class SaasPaymentService : ISaasPaymentService
{
    private readonly IRepository<SaaSPaymentTransaction> _txnRepository;
    private readonly IRepository<SaasWebhookEvent> _webhookRepository;
    private readonly IRepository<SubscriptionPlan> _planRepository;
    private readonly IRepository<TenantSubscription> _subscriptionRepository;
    private readonly IRepository<Company> _companyRepository;
    private readonly ISubscriptionService _subscriptionService;
    private readonly IEnumerable<ISaasPaymentGateway> _gateways;
    private readonly IUnitOfWork _unitOfWork;
    private readonly ICurrentUserService _currentUserService;
    private readonly IDateTimeService _dateTimeService;
    private readonly ILogger<SaasPaymentService> _logger;
    private readonly ISAdminMonitoringService? _monitoringService;
    private readonly IRepository<SubscriptionInvoice>? _subscriptionInvoiceRepository;

    public SaasPaymentService(
        IRepository<SaaSPaymentTransaction> txnRepository,
        IRepository<SaasWebhookEvent> webhookRepository,
        IRepository<SubscriptionPlan> planRepository,
        IRepository<TenantSubscription> subscriptionRepository,
        IRepository<Company> companyRepository,
        ISubscriptionService subscriptionService,
        IEnumerable<ISaasPaymentGateway> gateways,
        IUnitOfWork unitOfWork,
        ICurrentUserService currentUserService,
        IDateTimeService dateTimeService,
        ILogger<SaasPaymentService> logger,
        ISAdminMonitoringService? monitoringService = null,
        IRepository<SubscriptionInvoice>? subscriptionInvoiceRepository = null)
    {
        _txnRepository = txnRepository;
        _webhookRepository = webhookRepository;
        _planRepository = planRepository;
        _subscriptionRepository = subscriptionRepository;
        _companyRepository = companyRepository;
        _subscriptionService = subscriptionService;
        _gateways = gateways;
        _unitOfWork = unitOfWork;
        _currentUserService = currentUserService;
        _dateTimeService = dateTimeService;
        _logger = logger;
        _monitoringService = monitoringService;
        _subscriptionInvoiceRepository = subscriptionInvoiceRepository;
    }

    private ISaasPaymentGateway? ResolveGateway(SaasGatewayProvider provider) =>
        _gateways.FirstOrDefault(g => g.Provider == provider);

    public async Task<ApiResponse<SaasCheckoutSessionDto>> InitiateCheckoutAsync(
        InitiateSaasCheckoutDto dto,
        CancellationToken cancellationToken = default)
    {
        var companyId = _currentUserService.CompanyId ?? 0;
        if (companyId <= 0)
        {
            return ApiResponse<SaasCheckoutSessionDto>.Fail("Authenticated tenant context is required.");
        }

        var plan = await _planRepository.FirstOrDefaultAsync(p => p.Id == dto.PlanId && p.IsActive, cancellationToken);
        if (plan == null)
        {
            return ApiResponse<SaasCheckoutSessionDto>.Fail("Selected subscription plan is unavailable.");
        }

        var amount = dto.BillingCycle == SubscriptionBillingCycle.Yearly ? plan.YearlyPrice : plan.MonthlyPrice;
        if (amount <= 0)
        {
            return ApiResponse<SaasCheckoutSessionDto>.Fail("Selected plan/cycle has zero payable amount; activate trial directly instead.");
        }

        var idempotencyKey = string.IsNullOrWhiteSpace(dto.IdempotencyKey)
            ? $"saas_{companyId}_{plan.Id}_{dto.BillingCycle}_{Guid.NewGuid():N}"
            : dto.IdempotencyKey.Trim();

        var existing = await _txnRepository.Query()
            .FirstOrDefaultAsync(t => t.IdempotencyKey == idempotencyKey && t.CompanyId == companyId, cancellationToken);
        if (existing != null)
        {
            return ApiResponse<SaasCheckoutSessionDto>.Ok(new SaasCheckoutSessionDto(
                existing.Id,
                existing.CompanyId,
                existing.PlanId,
                plan.PlanName,
                existing.BillingCycle,
                existing.GatewayProvider,
                existing.GatewayOrderId,
                existing.IdempotencyKey,
                existing.Amount,
                existing.CurrencyCode,
                null,
                existing.Status), "Returning existing idempotent checkout session.");
        }

        var gateway = ResolveGateway(dto.Provider);
        if (gateway == null)
        {
            return ApiResponse<SaasCheckoutSessionDto>.Fail($"Payment gateway '{dto.Provider}' is not registered.");
        }

        var orderRes = await gateway.CreateOrderAsync(amount, "INR", idempotencyKey[..Math.Min(36, idempotencyKey.Length)], cancellationToken);
        if (!orderRes.Success)
        {
            return ApiResponse<SaasCheckoutSessionDto>.Fail(orderRes.ErrorMessage ?? "Failed to initiate payment order.");
        }

        var sub = await _subscriptionRepository.Query()
            .Where(s => s.CompanyId == companyId && s.IsActive)
            .OrderByDescending(s => s.CreatedAtUtc)
            .FirstOrDefaultAsync(cancellationToken);

        var txn = new SaaSPaymentTransaction
        {
            CompanyId = companyId,
            SubscriptionId = sub?.Id,
            PlanId = plan.Id,
            BillingCycle = dto.BillingCycle,
            GatewayProvider = dto.Provider,
            GatewayOrderId = orderRes.GatewayOrderId,
            IdempotencyKey = idempotencyKey,
            Amount = amount,
            CurrencyCode = "INR",
            Status = SaasPaymentStatus.Initiated,
            IsActive = true
        };

        await _txnRepository.AddAsync(txn, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return ApiResponse<SaasCheckoutSessionDto>.Ok(new SaasCheckoutSessionDto(
            txn.Id,
            txn.CompanyId,
            txn.PlanId,
            plan.PlanName,
            txn.BillingCycle,
            txn.GatewayProvider,
            txn.GatewayOrderId,
            txn.IdempotencyKey,
            txn.Amount,
            txn.CurrencyCode,
            orderRes.PublicKey,
            txn.Status));
    }

    public async Task<ApiResponse<TenantSubscriptionDto>> VerifyAndActivateAsync(
        VerifySaasPaymentDto dto,
        CancellationToken cancellationToken = default)
    {
        var companyId = _currentUserService.CompanyId ?? 0;
        if (companyId <= 0)
        {
            return ApiResponse<TenantSubscriptionDto>.Fail("Authenticated tenant context is required.");
        }

        var txn = await _txnRepository.Query()
            .FirstOrDefaultAsync(t => t.Id == dto.TransactionId && t.CompanyId == companyId && t.GatewayOrderId == dto.GatewayOrderId, cancellationToken);

        if (txn == null)
        {
            return ApiResponse<TenantSubscriptionDto>.Fail("SaaS payment transaction not found for this tenant.");
        }

        // Idempotency guard: if already Succeeded, return current active subscription without duplicate activation
        if (txn.Status == SaasPaymentStatus.Succeeded)
        {
            return await _subscriptionService.GetTenantSubscriptionByCompanyIdAsync(companyId, cancellationToken);
        }

        var gateway = ResolveGateway(txn.GatewayProvider);
        if (gateway == null || !gateway.VerifyPaymentSignature(dto.GatewayOrderId, dto.GatewayPaymentId, dto.GatewaySignature))
        {
            txn.Status = SaasPaymentStatus.Failed;
            txn.FailureReason = "Payment signature verification failed.";
            _txnRepository.Update(txn);
            await _unitOfWork.SaveChangesAsync(cancellationToken);

            return ApiResponse<TenantSubscriptionDto>.Fail("Payment signature verification failed.");
        }

        txn.GatewayPaymentId = dto.GatewayPaymentId;
        txn.GatewaySignature = dto.GatewaySignature;
        txn.Status = SaasPaymentStatus.Succeeded;
        txn.PaidAtUtc = _dateTimeService.UtcNow;
        txn.FailureReason = null;
        _txnRepository.Update(txn);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var activated = await _subscriptionService.ActivatePaidSubscriptionAsync(
            companyId,
            txn.PlanId,
            txn.BillingCycle,
            txn.Id,
            txn.Amount,
            cancellationToken);

        if (activated.Success && activated.Data != null)
        {
            txn.SubscriptionId = activated.Data.Id;
            _txnRepository.Update(txn);
            await _unitOfWork.SaveChangesAsync(cancellationToken);
        }

        return activated;
    }

    public async Task<ApiResponse<SaasPaymentTransactionDto>> RecordFailureAsync(
        RecordSaasPaymentFailureDto dto,
        CancellationToken cancellationToken = default)
    {
        var companyId = _currentUserService.CompanyId ?? 0;
        var txn = await _txnRepository.Query()
            .Include(t => t.Company)
            .Include(t => t.Plan)
            .FirstOrDefaultAsync(t => t.Id == dto.TransactionId && t.CompanyId == companyId, cancellationToken);

        if (txn == null)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail("Transaction not found.");
        }
        if (txn.Status == SaasPaymentStatus.Succeeded)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail("Cannot mark a succeeded transaction as failed.");
        }

        txn.Status = SaasPaymentStatus.Failed;
        txn.FailureReason = string.IsNullOrWhiteSpace(dto.FailureReason) ? "Payment failed at gateway." : dto.FailureReason.Trim();
        _txnRepository.Update(txn);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return ApiResponse<SaasPaymentTransactionDto>.Ok(MapDto(txn));
    }

    public async Task<ApiResponse<SaasWebhookProcessResultDto>> ProcessWebhookAsync(
        SaasGatewayProvider provider,
        string rawPayload,
        string signatureHeader,
        CancellationToken cancellationToken = default)
    {
        var gateway = ResolveGateway(provider);
        if (gateway == null)
        {
            return ApiResponse<SaasWebhookProcessResultDto>.Fail("Unsupported payment gateway provider.");
        }

        var signatureValid = gateway.VerifyWebhookSignature(rawPayload, signatureHeader);
        string eventId = string.Empty;
        string eventType = "unknown";
        string? orderId = null;
        string? paymentId = null;
        string? failureReason = null;

        try
        {
            using var doc = JsonDocument.Parse(rawPayload);
            var root = doc.RootElement;
            if (root.TryGetProperty("eventId", out var eid)) eventId = eid.GetString() ?? string.Empty;
            if (string.IsNullOrWhiteSpace(eventId) && root.TryGetProperty("id", out var rid)) eventId = rid.GetString() ?? string.Empty;
            if (root.TryGetProperty("event", out var ev)) eventType = ev.GetString() ?? "unknown";
            if (root.TryGetProperty("orderId", out var oid)) orderId = oid.GetString();
            if (root.TryGetProperty("paymentId", out var pid)) paymentId = pid.GetString();
            if (root.TryGetProperty("reason", out var rsn)) failureReason = rsn.GetString();

            // Support standard Razorpay nested payload.payment.entity structure
            if (root.TryGetProperty("payload", out var payloadEl) &&
                payloadEl.TryGetProperty("payment", out var payEl) &&
                payEl.TryGetProperty("entity", out var entityEl))
            {
                if (entityEl.TryGetProperty("order_id", out var rzpOid)) orderId ??= rzpOid.GetString();
                if (entityEl.TryGetProperty("id", out var rzpPid)) paymentId ??= rzpPid.GetString();
                if (entityEl.TryGetProperty("error_description", out var rzpErr)) failureReason ??= rzpErr.GetString();
            }
        }
        catch (JsonException)
        {
            return ApiResponse<SaasWebhookProcessResultDto>.Fail("Malformed webhook JSON payload.");
        }

        if (string.IsNullOrWhiteSpace(eventId))
        {
            return ApiResponse<SaasWebhookProcessResultDto>.Fail("Webhook event ID is required.");
        }

        if (!signatureValid)
        {
            _logger.LogWarning("Rejected SaaS webhook {EventId} for provider {Provider}: invalid signature.", eventId, provider);
            return ApiResponse<SaasWebhookProcessResultDto>.Fail("Invalid webhook signature.");
        }

        // Duplicate webhook replay protection
        var alreadyProcessed = await _webhookRepository.Query()
            .AnyAsync(w => w.Provider == provider && w.EventId == eventId, cancellationToken);
        if (alreadyProcessed)
        {
            return ApiResponse<SaasWebhookProcessResultDto>.Ok(new SaasWebhookProcessResultDto(
                Accepted: true,
                IsDuplicate: true,
                EventId: eventId,
                EventType: eventType,
                Message: "Duplicate webhook event already processed; skipped idempotently."));
        }

        var payloadHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(rawPayload))).ToLowerInvariant();
        string statusMsg = "Ignored";

        if (!string.IsNullOrWhiteSpace(orderId))
        {
            var txn = await _txnRepository.Query()
                .IgnoreQueryFilters()
                .FirstOrDefaultAsync(t => t.GatewayOrderId == orderId && t.GatewayProvider == provider, cancellationToken);

            if (txn != null)
            {
                if (eventType is "payment.captured" or "subscription.charged" or "payment.succeeded")
                {
                    if (txn.Status != SaasPaymentStatus.Succeeded)
                    {
                        txn.Status = SaasPaymentStatus.Succeeded;
                        txn.GatewayPaymentId = paymentId ?? txn.GatewayPaymentId;
                        txn.PaidAtUtc = _dateTimeService.UtcNow;
                        txn.FailureReason = null;
                        _txnRepository.Update(txn);
                        await _unitOfWork.SaveChangesAsync(cancellationToken);

                        var actRes = await _subscriptionService.ActivatePaidSubscriptionAsync(
                            txn.CompanyId, txn.PlanId, txn.BillingCycle, txn.Id, txn.Amount, cancellationToken);
                        if (actRes.Success && actRes.Data != null)
                        {
                            txn.SubscriptionId = actRes.Data.Id;
                            _txnRepository.Update(txn);
                        }
                        statusMsg = "SubscriptionActivated";
                    }
                    else
                    {
                        statusMsg = "AlreadySucceededIdempotent";
                    }
                }
                else if (eventType is "payment.failed")
                {
                    if (txn.Status != SaasPaymentStatus.Succeeded)
                    {
                        txn.Status = SaasPaymentStatus.Failed;
                        txn.FailureReason = failureReason ?? "Webhook reported payment failure.";
                        _txnRepository.Update(txn);
                        statusMsg = "MarkedFailed";
                    }
                }
            }
        }

        await _webhookRepository.AddAsync(new SaasWebhookEvent
        {
            Provider = provider,
            EventId = eventId,
            EventType = eventType,
            SignatureVerified = true,
            PayloadHash = payloadHash,
            ProcessedStatus = statusMsg,
            ProcessedAtUtc = _dateTimeService.UtcNow
        }, cancellationToken);

        await _unitOfWork.SaveChangesAsync(cancellationToken);

        return ApiResponse<SaasWebhookProcessResultDto>.Ok(new SaasWebhookProcessResultDto(
            Accepted: true,
            IsDuplicate: false,
            EventId: eventId,
            EventType: eventType,
            Message: $"Webhook processed ({statusMsg})."));
    }

    public async Task<ApiResponse<SaasPaymentTransactionDto>> RefundTransactionAsync(
        long transactionId,
        RefundSaasPaymentDto dto,
        CancellationToken cancellationToken = default)
    {
        var txn = await _txnRepository.Query()
            .IgnoreQueryFilters()
            .Include(t => t.Company)
            .Include(t => t.Plan)
            .FirstOrDefaultAsync(t => t.Id == transactionId, cancellationToken);

        if (txn == null)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail("SaaS payment transaction not found.");
        }
        if (txn.Status != SaasPaymentStatus.Succeeded)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail("Only succeeded SaaS transactions can be refunded.");
        }

        var refundAmt = dto.Amount ?? txn.Amount;
        if (refundAmt <= 0 || refundAmt > txn.Amount)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail("Refund amount must be between 0.01 and the original transaction amount.");
        }

        var gateway = ResolveGateway(txn.GatewayProvider);
        if (gateway == null)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail("Gateway provider unavailable for refund.");
        }

        var refundRes = await gateway.RefundPaymentAsync(txn.GatewayPaymentId ?? txn.GatewayOrderId, refundAmt, dto.Reason, cancellationToken);
        if (!refundRes.Success)
        {
            return ApiResponse<SaasPaymentTransactionDto>.Fail(refundRes.ErrorMessage ?? "Refund failed at gateway.");
        }

        txn.Status = SaasPaymentStatus.Refunded;
        txn.RefundReference = refundRes.RefundReference;
        txn.RefundedAmount = refundAmt;
        txn.RefundedAtUtc = _dateTimeService.UtcNow;
        txn.FailureReason = string.IsNullOrWhiteSpace(dto.Reason) ? txn.FailureReason : $"Refunded: {dto.Reason.Trim()}";
        _txnRepository.Update(txn);

        if (_subscriptionInvoiceRepository != null)
        {
            var saasInvoices = await _subscriptionInvoiceRepository.Query()
                .IgnoreQueryFilters()
                .Where(inv => inv.SaaSPaymentTransactionId == txn.Id && inv.Status != SubscriptionInvoiceStatus.Void)
                .ToListAsync(cancellationToken);
            foreach (var inv in saasInvoices)
            {
                inv.Status = SubscriptionInvoiceStatus.Void;
                inv.Notes = $"Voided due to refund {txn.RefundReference}: {dto.Reason}";
                _subscriptionInvoiceRepository.Update(inv);
            }
        }

        await _unitOfWork.SaveChangesAsync(cancellationToken);

        // If full refund, revoke active subscription entitlement immediately
        if (refundAmt >= txn.Amount)
        {
            await _subscriptionService.UpdateSubscriptionStatusAsync(
                txn.CompanyId,
                new UpdateTenantSubscriptionStatusDto(TenantStatus.Cancelled, $"Full refund processed ({txn.RefundReference}): {dto.Reason}"),
                cancellationToken);
        }

        if (_monitoringService != null)
        {
            await _monitoringService.RecordAuditAsync(
                "SaasPaymentRefunded",
                "SaaSPaymentTransaction",
                txn.Id.ToString(),
                txn.CompanyId,
                null,
                "Succeeded",
                $"Refunded {refundAmt:0.00} Ref={txn.RefundReference}, Reason={dto.Reason}",
                cancellationToken);
        }

        return ApiResponse<SaasPaymentTransactionDto>.Ok(MapDto(txn), "SaaS payment refunded.");
    }

    public async Task<ApiResponse<List<SaasPaymentTransactionDto>>> GetMyPaymentHistoryAsync(CancellationToken cancellationToken = default)
    {
        var companyId = _currentUserService.CompanyId;
        if (!companyId.HasValue || companyId.Value <= 0)
        {
            return ApiResponse<List<SaasPaymentTransactionDto>>.Fail("Authenticated tenant context is required.");
        }
        return await GetAllTransactionsAsync(companyId.Value, null, cancellationToken);
    }

    public async Task<ApiResponse<List<SaasPaymentTransactionDto>>> GetAllTransactionsAsync(
        long? companyId = null,
        SaasPaymentStatus? status = null,
        CancellationToken cancellationToken = default)
    {
        var isSAdmin = string.Equals(_currentUserService.Role, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase);
        if (!isSAdmin)
        {
            companyId = _currentUserService.CompanyId;
            if (!companyId.HasValue || companyId.Value <= 0)
            {
                return ApiResponse<List<SaasPaymentTransactionDto>>.Fail("Authenticated tenant context is required.");
            }
        }

        var query = _txnRepository.Query()
            .Include(t => t.Company)
            .Include(t => t.Plan)
            .AsNoTracking();

        if (companyId.HasValue)
        {
            query = query.Where(t => t.CompanyId == companyId.Value);
        }
        if (status.HasValue)
        {
            query = query.Where(t => t.Status == status.Value);
        }

        var list = await query
            .OrderByDescending(t => t.CreatedAtUtc)
            .ThenByDescending(t => t.Id)
            .ToListAsync(cancellationToken);

        return ApiResponse<List<SaasPaymentTransactionDto>>.Ok(list.Select(MapDto).ToList());
    }

    private static SaasPaymentTransactionDto MapDto(SaaSPaymentTransaction t) => new(
        t.Id,
        t.CompanyId,
        t.Company?.CompanyName ?? $"Tenant #{t.CompanyId}",
        t.SubscriptionId,
        t.PlanId,
        t.Plan?.PlanName ?? "Subscription Plan",
        t.BillingCycle,
        t.GatewayProvider,
        t.GatewayOrderId,
        t.GatewayPaymentId,
        t.IdempotencyKey,
        t.Amount,
        t.CurrencyCode,
        t.Status,
        t.FailureReason,
        t.RefundReference,
        t.RefundedAmount,
        t.RefundedAtUtc,
        t.PaidAtUtc,
        t.CreatedAtUtc);
}
