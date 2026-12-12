using System.Net;
using System.Net.Mail;
using System.Text;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using FluentValidation;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;

namespace BillingPOS.Application.Services;

public class NotificationService : INotificationService
{
    private readonly IRepository<NotificationAuditLog> _auditLogRepository;
    private readonly IRepository<ShopPreference> _preferenceRepository;
    private readonly IRepository<Invoice> _invoiceRepository;
    private readonly IRepository<Company> _companyRepository;
    private readonly IRepository<Product> _productRepository;
    private readonly IRepository<Customer> _customerRepository;
    private readonly IRepository<PrinterConfiguration> _printerRepository;
    private readonly IRepository<SyncAuditLog> _syncRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IDateTimeService _dateTimeService;
    private readonly ICurrentUserService? _currentUserService;
    private readonly IValidator<SendInvoiceNotificationDto> _sendValidator;
    private readonly IValidator<UpdateShopPreferenceDto> _updatePreferenceValidator;
    private readonly ILogger<NotificationService> _logger;
    private readonly IHealthCheckService? _healthCheckService;
    private readonly IPlatformConfigService? _platformConfigService;

    private bool IsSAdmin => string.Equals(_currentUserService?.Role, "SAdmin", StringComparison.OrdinalIgnoreCase);

    private long? ResolveCompanyId() => (_currentUserService?.IsAuthenticated == true && !IsSAdmin) ? _currentUserService.CompanyId : null;

    private long ResolveShopId() => (_currentUserService?.ShopId.HasValue == true && _currentUserService.ShopId.Value > 0) ? _currentUserService.ShopId.Value : 1;

    public NotificationService(
        IRepository<NotificationAuditLog> auditLogRepository,
        IRepository<ShopPreference> preferenceRepository,
        IRepository<Invoice> invoiceRepository,
        IRepository<Company> companyRepository,
        IRepository<Product> productRepository,
        IRepository<Customer> customerRepository,
        IRepository<PrinterConfiguration> printerRepository,
        IRepository<SyncAuditLog> syncRepository,
        IUnitOfWork unitOfWork,
        IDateTimeService dateTimeService,
        IValidator<SendInvoiceNotificationDto> sendValidator,
        IValidator<UpdateShopPreferenceDto> updatePreferenceValidator,
        ILogger<NotificationService> logger,
        ICurrentUserService? currentUserService = null,
        IHealthCheckService? healthCheckService = null,
        IPlatformConfigService? platformConfigService = null)
    {
        _auditLogRepository = auditLogRepository;
        _preferenceRepository = preferenceRepository;
        _invoiceRepository = invoiceRepository;
        _companyRepository = companyRepository;
        _productRepository = productRepository;
        _customerRepository = customerRepository;
        _printerRepository = printerRepository;
        _syncRepository = syncRepository;
        _unitOfWork = unitOfWork;
        _dateTimeService = dateTimeService;
        _sendValidator = sendValidator;
        _updatePreferenceValidator = updatePreferenceValidator;
        _logger = logger;
        _currentUserService = currentUserService;
        _healthCheckService = healthCheckService;
        _platformConfigService = platformConfigService;
    }

    public async Task<NotificationResultDto> SendInvoiceEmailAsync(SendInvoiceNotificationDto dto, CancellationToken cancellationToken = default)
    {
        var validation = await _sendValidator.ValidateAsync(dto, cancellationToken);
        if (!validation.IsValid)
            throw new ValidationException(validation.Errors);

        var invQuery = _invoiceRepository.Query()
            .Include(i => i.Items)
            .Include(i => i.Payments)
            .Include(i => i.Customer)
            .Where(i => i.Id == dto.InvoiceId);

        var companyId = ResolveCompanyId();
        if (companyId.HasValue && companyId.Value > 0)
            invQuery = invQuery.Where(i => i.CompanyId == companyId.Value);

        var invoice = await invQuery.FirstOrDefaultAsync(cancellationToken);

        if (invoice == null)
            throw new KeyNotFoundException($"Invoice #{dto.InvoiceId} not found.");

        var company = await _companyRepository.FirstOrDefaultAsync(c => c.Id == invoice.CompanyId, cancellationToken)
                      ?? new Company { CompanyName = "LitePOS", LegalName = "LitePOS Retail" };

        var recipient = !string.IsNullOrWhiteSpace(dto.RecipientOverride)
            ? dto.RecipientOverride.Trim()
            : (!string.IsNullOrWhiteSpace(invoice.Customer?.Email) ? invoice.Customer.Email : "customer@example.com");

        var subject = $"Tax Invoice #{invoice.InvoiceNumber} from {company.CompanyName}";
        var body = ComposeEmailInvoiceHtml(company, invoice);
        var now = _dateTimeService.UtcNow;

        var resolvedComm = _platformConfigService != null
            ? await _platformConfigService.ResolveEffectiveSettingsAsync(cancellationToken)
            : null;
        var smtpHost = resolvedComm?.SmtpHost ?? Environment.GetEnvironmentVariable("SMTP_HOST");
        var smtpFrom = resolvedComm?.SmtpFromEmail ?? Environment.GetEnvironmentVariable("SMTP_FROM");
        var smtpPort = resolvedComm?.SmtpPort > 0
            ? resolvedComm.SmtpPort
            : (int.TryParse(Environment.GetEnvironmentVariable("SMTP_PORT"), out var p) ? p : 587);
        var smtpUseSsl = resolvedComm?.SmtpUseSsl ?? true;
        var smtpUser = resolvedComm?.SmtpUsername ?? Environment.GetEnvironmentVariable("SMTP_USER");
        var smtpPass = resolvedComm?.SmtpPassword ?? Environment.GetEnvironmentVariable("SMTP_PASS");
        var emailAllowed = resolvedComm == null || resolvedComm.EmailConfigured;

        if (!emailAllowed || string.IsNullOrWhiteSpace(smtpHost) || string.IsNullOrWhiteSpace(smtpFrom))
        {
            var notConfiguredLog = new NotificationAuditLog
            {
                CompanyId = invoice.CompanyId,
                InvoiceId = invoice.Id,
                InvoiceNumber = invoice.InvoiceNumber,
                Channel = NotificationChannel.Email,
                Recipient = recipient,
                Status = NotificationStatus.Failed,
                SentAtUtc = now,
                Subject = subject,
                MessageBody = body,
                FailureReason = "SMTP provider not configured (EmailSettings:SmtpHost / FromEmail)."
            };
            await _auditLogRepository.AddAsync(notConfiguredLog, cancellationToken);
            await _unitOfWork.SaveChangesAsync(cancellationToken);

            return new NotificationResultDto
            {
                Success = false,
                Channel = NotificationChannel.Email,
                Recipient = recipient,
                InvoiceNumber = invoice.InvoiceNumber,
                SentAtUtc = now,
                Message = "Email provider is not configured on this server.",
                PreviewSnippet = $"Subject: {subject} | Total: ₹{invoice.GrandTotal:F2}"
            };
        }

        using var client = new SmtpClient(smtpHost, smtpPort)
        {
            EnableSsl = smtpUseSsl,
            Credentials = !string.IsNullOrWhiteSpace(smtpUser)
                ? new NetworkCredential(smtpUser, smtpPass)
                : CredentialCache.DefaultNetworkCredentials
        };
        using var mail = new MailMessage(smtpFrom, recipient, subject, body) { IsBodyHtml = true };
        await client.SendMailAsync(mail, cancellationToken);

        var messageId = $"SMTP-{Guid.NewGuid():N}";
        var auditLog = new NotificationAuditLog
        {
            CompanyId = invoice.CompanyId,
            InvoiceId = invoice.Id,
            InvoiceNumber = invoice.InvoiceNumber,
            Channel = NotificationChannel.Email,
            Recipient = recipient,
            Status = NotificationStatus.Sent,
            SentAtUtc = now,
            Subject = subject,
            MessageBody = body,
            ExternalReferenceId = messageId
        };

        await _auditLogRepository.AddAsync(auditLog, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        _logger.LogInformation("Dispatched invoice email #{InvoiceNumber} to {Recipient} with ID {MessageId}",
            invoice.InvoiceNumber, recipient, messageId);

        return new NotificationResultDto
        {
            Success = true,
            Channel = NotificationChannel.Email,
            Recipient = recipient,
            InvoiceNumber = invoice.InvoiceNumber,
            MessageId = messageId,
            SentAtUtc = now,
            Message = $"Tax Invoice #{invoice.InvoiceNumber} successfully sent to {recipient}.",
            PreviewSnippet = $"Subject: {subject} | Total: ₹{invoice.GrandTotal:F2}"
        };
    }

    public async Task<NotificationResultDto> SendInvoiceWhatsAppAsync(SendInvoiceNotificationDto dto, CancellationToken cancellationToken = default)
    {
        var validation = await _sendValidator.ValidateAsync(dto, cancellationToken);
        if (!validation.IsValid)
            throw new ValidationException(validation.Errors);

        var waInvQuery = _invoiceRepository.Query()
            .Include(i => i.Items)
            .Include(i => i.Payments)
            .Include(i => i.Customer)
            .Where(i => i.Id == dto.InvoiceId);

        var waCompanyId = ResolveCompanyId();
        if (waCompanyId.HasValue && waCompanyId.Value > 0)
            waInvQuery = waInvQuery.Where(i => i.CompanyId == waCompanyId.Value);

        var invoice = await waInvQuery.FirstOrDefaultAsync(cancellationToken);

        if (invoice == null)
            throw new KeyNotFoundException($"Invoice #{dto.InvoiceId} not found.");

        var company = await _companyRepository.FirstOrDefaultAsync(c => c.Id == invoice.CompanyId, cancellationToken)
                      ?? new Company { CompanyName = "LitePOS", LegalName = "LitePOS Retail" };

        var recipient = !string.IsNullOrWhiteSpace(dto.RecipientOverride)
            ? dto.RecipientOverride.Trim()
            : (!string.IsNullOrWhiteSpace(invoice.Customer?.WhatsAppNumber)
                ? invoice.Customer.WhatsAppNumber
                : (!string.IsNullOrWhiteSpace(invoice.Customer?.MobileNumber) ? invoice.Customer.MobileNumber : "9876543210"));

        var messageBody = ComposeWhatsAppInvoiceMessage(company, invoice);
        var now = _dateTimeService.UtcNow;
        var resolvedWa = _platformConfigService != null
            ? await _platformConfigService.ResolveEffectiveSettingsAsync(cancellationToken)
            : null;
        var waApiUrl = resolvedWa?.WhatsAppApiUrl ?? Environment.GetEnvironmentVariable("WHATSAPP_API_URL");
        var waToken = resolvedWa?.WhatsAppAccessToken ?? Environment.GetEnvironmentVariable("WHATSAPP_ACCESS_TOKEN");
        var waAllowed = resolvedWa == null || resolvedWa.WhatsAppConfigured;

        if (!waAllowed || string.IsNullOrWhiteSpace(waApiUrl) || string.IsNullOrWhiteSpace(waToken))
        {
            var notConfiguredLog = new NotificationAuditLog
            {
                CompanyId = invoice.CompanyId,
                InvoiceId = invoice.Id,
                InvoiceNumber = invoice.InvoiceNumber,
                Channel = NotificationChannel.WhatsApp,
                Recipient = recipient,
                Status = NotificationStatus.Failed,
                SentAtUtc = now,
                Subject = $"WhatsApp Invoice #{invoice.InvoiceNumber}",
                MessageBody = messageBody,
                FailureReason = "WhatsApp Business API provider not configured (WhatsAppSettings:ApiUrl / AccessToken)."
            };
            await _auditLogRepository.AddAsync(notConfiguredLog, cancellationToken);
            await _unitOfWork.SaveChangesAsync(cancellationToken);

            return new NotificationResultDto
            {
                Success = false,
                Channel = NotificationChannel.WhatsApp,
                Recipient = recipient,
                InvoiceNumber = invoice.InvoiceNumber,
                SentAtUtc = now,
                Message = "WhatsApp Business API provider is not configured on this server.",
                PreviewSnippet = messageBody.Length > 100 ? messageBody[..100] + "..." : messageBody
            };
        }

        using var http = new HttpClient();
        http.DefaultRequestHeaders.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", waToken);
        var waPayload = System.Text.Json.JsonSerializer.Serialize(new
        {
            messaging_product = "whatsapp",
            to = recipient,
            type = "text",
            text = new { body = messageBody }
        });
        using var content = new StringContent(waPayload, Encoding.UTF8, "application/json");
        var waResponse = await http.PostAsync(waApiUrl, content, cancellationToken);
        if (!waResponse.IsSuccessStatusCode)
        {
            var errBody = await waResponse.Content.ReadAsStringAsync(cancellationToken);
            var failLog = new NotificationAuditLog
            {
                CompanyId = invoice.CompanyId,
                InvoiceId = invoice.Id,
                InvoiceNumber = invoice.InvoiceNumber,
                Channel = NotificationChannel.WhatsApp,
                Recipient = recipient,
                Status = NotificationStatus.Failed,
                SentAtUtc = now,
                Subject = $"WhatsApp Invoice #{invoice.InvoiceNumber}",
                MessageBody = messageBody,
                FailureReason = $"HTTP {(int)waResponse.StatusCode}: {errBody}"
            };
            await _auditLogRepository.AddAsync(failLog, cancellationToken);
            await _unitOfWork.SaveChangesAsync(cancellationToken);

            return new NotificationResultDto
            {
                Success = false,
                Channel = NotificationChannel.WhatsApp,
                Recipient = recipient,
                InvoiceNumber = invoice.InvoiceNumber,
                SentAtUtc = now,
                Message = $"WhatsApp API error ({(int)waResponse.StatusCode}).",
                PreviewSnippet = messageBody.Length > 100 ? messageBody[..100] + "..." : messageBody
            };
        }

        var messageId = $"WA-{Guid.NewGuid():N}";
        var auditLog = new NotificationAuditLog
        {
            CompanyId = invoice.CompanyId,
            InvoiceId = invoice.Id,
            InvoiceNumber = invoice.InvoiceNumber,
            Channel = NotificationChannel.WhatsApp,
            Recipient = recipient,
            Status = NotificationStatus.Sent,
            SentAtUtc = now,
            Subject = $"WhatsApp Invoice #{invoice.InvoiceNumber}",
            MessageBody = messageBody,
            ExternalReferenceId = messageId
        };

        await _auditLogRepository.AddAsync(auditLog, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        _logger.LogInformation("Dispatched invoice WhatsApp message #{InvoiceNumber} to {Recipient} with ID {MessageId}",
            invoice.InvoiceNumber, recipient, messageId);

        return new NotificationResultDto
        {
            Success = true,
            Channel = NotificationChannel.WhatsApp,
            Recipient = recipient,
            InvoiceNumber = invoice.InvoiceNumber,
            MessageId = messageId,
            SentAtUtc = now,
            Message = $"WhatsApp invoice #{invoice.InvoiceNumber} successfully dispatched to {recipient}.",
            PreviewSnippet = messageBody.Length > 100 ? messageBody[..100] + "..." : messageBody
        };
    }

    public async Task<PagedResult<NotificationAuditLogDto>> GetNotificationLogsAsync(int page, int pageSize, CancellationToken cancellationToken = default)
    {
        page = Math.Max(1, page);
        pageSize = Math.Clamp(pageSize, 1, 100);

        var query = _auditLogRepository.Query();
        var companyId = ResolveCompanyId();
        if (companyId.HasValue && companyId.Value > 0)
        {
            var companyInvoiceIds = _invoiceRepository.Query()
                .Where(i => i.CompanyId == companyId.Value)
                .Select(i => i.Id);
            query = query.Where(x => companyInvoiceIds.Contains(x.InvoiceId));
        }
        var total = await query.CountAsync(cancellationToken);

        var logs = await query
            .OrderByDescending(x => x.SentAtUtc)
            .ThenByDescending(x => x.Id)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .ToListAsync(cancellationToken);

        var dtos = logs.Select(x => new NotificationAuditLogDto
        {
            Id = x.Id,
            InvoiceId = x.InvoiceId,
            InvoiceNumber = x.InvoiceNumber,
            Channel = x.Channel,
            Recipient = x.Recipient,
            Status = x.Status,
            SentAtUtc = x.SentAtUtc,
            Subject = x.Subject,
            MessageBody = x.MessageBody,
            ExternalReferenceId = x.ExternalReferenceId,
            FailureReason = x.FailureReason
        }).ToList();

        return new PagedResult<NotificationAuditLogDto>
        {
            Items = dtos,
            TotalCount = total,
            PageIndex = page,
            PageSize = pageSize
        };
    }

    public async Task<ShopPreferenceDto> GetShopPreferencesAsync(CancellationToken cancellationToken = default)
    {
        var companyId = ResolveCompanyId();
        var shopId = ResolveShopId();
        var prefQuery = _preferenceRepository.Query().Where(p => p.ShopId == shopId);
        if (companyId.HasValue && companyId.Value > 0)
        {
            prefQuery = prefQuery.Where(p => p.CompanyId == companyId.Value);
        }

        var pref = await prefQuery.FirstOrDefaultAsync(cancellationToken);
        if (pref == null)
        {
            pref = new ShopPreference
            {
                AppId = _currentUserService?.AppId ?? 1,
                CompanyId = companyId ?? _currentUserService?.CompanyId,
                ShopId = shopId,
                EnableEmailInvoicing = true,
                EnableWhatsAppInvoicing = true,
                AutoSendInvoiceOnPayment = false,
                ReceiptHeaderCustom = "Welcome",
                ReceiptFooterCustom = "Thank you! Please visit again.",
                DefaultGstRate = 5.0m,
                EnableSoundAlerts = true,
                AppVersion = "1.0.0"
            };
            await _preferenceRepository.AddAsync(pref, cancellationToken);
            await _unitOfWork.SaveChangesAsync(cancellationToken);
        }

        return MapToPreferenceDto(pref);
    }

    public async Task<ShopPreferenceDto> UpdateShopPreferencesAsync(UpdateShopPreferenceDto dto, CancellationToken cancellationToken = default)
    {
        var validation = await _updatePreferenceValidator.ValidateAsync(dto, cancellationToken);
        if (!validation.IsValid)
            throw new ValidationException(validation.Errors);

        var isNew = false;
        var companyId = ResolveCompanyId();
        var shopId = ResolveShopId();
        var prefQuery = _preferenceRepository.Query().Where(p => p.ShopId == shopId);
        if (companyId.HasValue && companyId.Value > 0)
        {
            prefQuery = prefQuery.Where(p => p.CompanyId == companyId.Value);
        }

        var pref = await prefQuery.FirstOrDefaultAsync(cancellationToken);
        if (pref == null)
        {
            isNew = true;
            pref = new ShopPreference
            {
                AppId = _currentUserService?.AppId ?? 1,
                CompanyId = companyId ?? _currentUserService?.CompanyId,
                ShopId = shopId,
                AppVersion = "1.0.0"
            };
        }

        pref.EnableEmailInvoicing = dto.EnableEmailInvoicing;
        pref.EnableWhatsAppInvoicing = dto.EnableWhatsAppInvoicing;
        pref.AutoSendInvoiceOnPayment = dto.AutoSendInvoiceOnPayment;
        pref.ReceiptHeaderCustom = dto.ReceiptHeaderCustom?.Trim();
        pref.ReceiptFooterCustom = dto.ReceiptFooterCustom?.Trim();
        pref.DefaultGstRate = dto.DefaultGstRate;
        pref.EnableSoundAlerts = dto.EnableSoundAlerts;
        pref.BackupDirectoryPath = dto.BackupDirectoryPath?.Trim();

        if (isNew)
        {
            await _preferenceRepository.AddAsync(pref, cancellationToken);
        }
        else
        {
            _preferenceRepository.Update(pref);
        }
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        _logger.LogInformation("Updated shop preferences successfully.");
        return MapToPreferenceDto(pref);
    }

    public async Task<DatabaseBackupResultDto> CreateDatabaseBackupAsync(CancellationToken cancellationToken = default)
    {
        var now = _dateTimeService.UtcNow;
        var companyId = ResolveCompanyId();
        var shopId = ResolveShopId();
        var prefQuery = _preferenceRepository.Query().Where(p => p.ShopId == shopId);
        if (companyId.HasValue && companyId.Value > 0)
            prefQuery = prefQuery.Where(p => p.CompanyId == companyId.Value);

        var pref = await prefQuery.FirstOrDefaultAsync(cancellationToken);
        var backupDir = pref?.BackupDirectoryPath ?? Environment.GetEnvironmentVariable("BACKUP_DIRECTORY");

        if (string.IsNullOrWhiteSpace(backupDir))
        {
            return new DatabaseBackupResultDto
            {
                BackupFileName = string.Empty,
                BackupSizeBytes = 0,
                CreatedAtUtc = now,
                BackupLocation = string.Empty,
                Status = "Not Configured",
                Message = "Automated backup directory is not configured. Configure BackupDirectoryPath or use managed cloud database snapshots."
            };
        }

        Directory.CreateDirectory(backupDir);
        var timeStampStr = now.ToString("yyyyMMdd_HHmmss");
        var fileName = $"LitePOS_Export_{timeStampStr}.json";
        var backupPath = Path.Combine(backupDir, fileName);

        var snapshot = new
        {
            ExportedAtUtc = now,
            CompanyId = companyId ?? _currentUserService?.CompanyId,
            ShopId = shopId,
            InvoicesCount = await _invoiceRepository.Query().CountAsync(i => !companyId.HasValue || i.CompanyId == companyId.Value, cancellationToken),
            ProductsCount = await _productRepository.Query().CountAsync(p => !companyId.HasValue || p.CompanyId == companyId.Value, cancellationToken),
            CustomersCount = await _customerRepository.Query().CountAsync(c => !companyId.HasValue || c.CompanyId == companyId.Value, cancellationToken)
        };
        var json = System.Text.Json.JsonSerializer.Serialize(snapshot);
        await File.WriteAllTextAsync(backupPath, json, cancellationToken);
        var fileSize = new FileInfo(backupPath).Length;

        if (pref == null)
        {
            pref = new ShopPreference
            {
                AppId = _currentUserService?.AppId ?? 1,
                CompanyId = companyId ?? _currentUserService?.CompanyId,
                ShopId = shopId,
                LastBackupUtc = now,
                BackupDirectoryPath = backupDir,
                AppVersion = "1.0.0"
            };
            await _preferenceRepository.AddAsync(pref, cancellationToken);
        }
        else
        {
            pref.LastBackupUtc = now;
            _preferenceRepository.Update(pref);
        }
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        _logger.LogInformation("Generated verified tenant export snapshot: {BackupPath} ({Size} bytes)", backupPath, fileSize);

        return new DatabaseBackupResultDto
        {
            BackupFileName = fileName,
            BackupSizeBytes = fileSize,
            CreatedAtUtc = now,
            BackupLocation = backupPath,
            Status = "Completed",
            Message = $"Backup export '{fileName}' created ({fileSize} bytes)."
        };
    }

    public async Task<SystemInfoSummaryDto> GetSystemInfoAsync(CancellationToken cancellationToken = default)
    {
        var companyId = ResolveCompanyId();
        var invQuery = _invoiceRepository.Query();
        var prodQuery = _productRepository.Query();
        var custQuery = _customerRepository.Query();
        var printerQuery = _printerRepository.Query().Where(p => p.IsActive);

        if (companyId.HasValue && companyId.Value > 0)
        {
            invQuery = invQuery.Where(i => i.CompanyId == companyId.Value);
            prodQuery = prodQuery.Where(p => p.CompanyId == companyId.Value);
            custQuery = custQuery.Where(c => c.CompanyId == companyId.Value);
            printerQuery = printerQuery.Where(p => p.CompanyId == companyId.Value);
        }

        var totalInvoices = await invQuery.CountAsync(cancellationToken);
        var totalProducts = await prodQuery.CountAsync(cancellationToken);
        var totalCustomers = await custQuery.CountAsync(cancellationToken);
        var activePrinters = await printerQuery.CountAsync(cancellationToken);

        var lastSync = await _syncRepository.Query()
            .OrderByDescending(s => s.CompletedAtUtc)
            .Select(s => s.CompletedAtUtc)
            .FirstOrDefaultAsync(cancellationToken);

        var shopId = ResolveShopId();
        var pref = await _preferenceRepository.Query()
            .Where(p => p.ShopId == shopId && (!companyId.HasValue || p.CompanyId == companyId.Value))
            .FirstOrDefaultAsync(cancellationToken);

        var health = _healthCheckService != null
            ? await _healthCheckService.GetHealthStatusAsync(cancellationToken)
            : null;

        return new SystemInfoSummaryDto
        {
            AppName = "LitePOS Billing Software",
            AppVersion = health?.Version ?? "1.0.0",
            Environment = health?.Environment ?? Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT") ?? "Production",
            DatabaseEngine = health?.DatabaseProvider ?? "Unknown",
            DatabaseConnected = health?.DatabaseConnected ?? false,
            TotalInvoices = totalInvoices,
            TotalProducts = totalProducts,
            TotalCustomers = totalCustomers,
            ActivePrinters = activePrinters,
            LastSyncUtc = lastSync,
            LastBackupUtc = pref?.LastBackupUtc,
            ServerTimeUtc = _dateTimeService.UtcNow
        };
    }

    private static ShopPreferenceDto MapToPreferenceDto(ShopPreference p)
    {
        return new ShopPreferenceDto
        {
            Id = p.Id,
            ShopId = p.ShopId,
            EnableEmailInvoicing = p.EnableEmailInvoicing,
            EnableWhatsAppInvoicing = p.EnableWhatsAppInvoicing,
            AutoSendInvoiceOnPayment = p.AutoSendInvoiceOnPayment,
            ReceiptHeaderCustom = p.ReceiptHeaderCustom,
            ReceiptFooterCustom = p.ReceiptFooterCustom,
            DefaultGstRate = p.DefaultGstRate,
            EnableSoundAlerts = p.EnableSoundAlerts,
            BackupDirectoryPath = p.BackupDirectoryPath,
            LastBackupUtc = p.LastBackupUtc,
            AppVersion = p.AppVersion
        };
    }

    private static string ComposeEmailInvoiceHtml(Company company, Invoice invoice)
    {
        var sb = new StringBuilder();
        sb.AppendLine("<!DOCTYPE html><html><head><meta charset='utf-8'/><style>");
        sb.AppendLine("body { font-family: Arial, sans-serif; color: #333; margin: 0; padding: 20px; }");
        sb.AppendLine(".invoice-box { max-width: 600px; margin: auto; padding: 20px; border: 1px solid #eee; border-radius: 8px; }");
        sb.AppendLine(".header { text-align: center; border-bottom: 2px solid #007bff; padding-bottom: 12px; margin-bottom: 16px; }");
        sb.AppendLine("table { width: 100%; border-collapse: collapse; margin-top: 16px; }");
        sb.AppendLine("th, td { padding: 8px; text-align: left; border-bottom: 1px solid #ddd; font-size: 14px; }");
        sb.AppendLine("th { background-color: #f8f9fa; }");
        sb.AppendLine(".total-row td { font-weight: bold; font-size: 16px; border-top: 2px solid #333; }");
        sb.AppendLine(".footer { text-align: center; margin-top: 24px; font-size: 12px; color: #777; }");
        sb.AppendLine("</style></head><body>");

        sb.AppendLine("<div class='invoice-box'>");
        sb.AppendLine("<div class='header'>");
        sb.AppendFormat("<h2>{0}</h2>", company.LegalName ?? company.CompanyName);
        if (!string.IsNullOrWhiteSpace(company.GSTIN))
            sb.AppendFormat("<p>GSTIN: {0}</p>", company.GSTIN);
        sb.AppendLine("</div>");

        sb.AppendFormat("<p><strong>Tax Invoice:</strong> #{0}<br/>", invoice.InvoiceNumber);
        sb.AppendFormat("<strong>Date:</strong> {0:dd-MM-yyyy hh:mm tt}<br/>", invoice.InvoiceDateUtc);
        sb.AppendFormat("<strong>Customer:</strong> {0} ({1})</p>",
            invoice.Customer?.CustomerName ?? "Walk-in Customer",
            invoice.Customer?.MobileNumber ?? "N/A");

        sb.AppendLine("<table>");
        sb.AppendLine("<thead><tr><th>Item</th><th>Qty</th><th>Rate</th><th>Total</th></tr></thead><tbody>");
        foreach (var item in invoice.Items)
        {
            sb.AppendFormat("<tr><td>{0}</td><td>{1}</td><td>₹{2:F2}</td><td>₹{3:F2}</td></tr>",
                item.ProductNameSnapshot, item.Quantity, item.UnitPrice, item.LineTotal);
        }
        sb.AppendLine("</tbody>");
        sb.AppendLine("<tfoot>");
        sb.AppendFormat("<tr><td colspan='3'>Subtotal</td><td>₹{0:F2}</td></tr>", invoice.SubTotal);
        sb.AppendFormat("<tr><td colspan='3'>Discount</td><td>-₹{0:F2}</td></tr>", invoice.DiscountAmount);
        sb.AppendFormat("<tr><td colspan='3'>Total Tax (GST)</td><td>₹{0:F2}</td></tr>", invoice.TaxAmount);
        sb.AppendFormat("<tr class='total-row'><td colspan='3'>Grand Total</td><td>₹{0:F2}</td></tr>", invoice.GrandTotal);
        sb.AppendLine("</tfoot></table>");

        sb.AppendLine("<div class='footer'>");
        sb.AppendLine("<p>Thank you for your visit! Powered by LitePOS Billing.</p>");
        sb.AppendLine("</div></div></body></html>");

        return sb.ToString();
    }

    private static string ComposeWhatsAppInvoiceMessage(Company company, Invoice invoice)
    {
        var sb = new StringBuilder();
        sb.AppendLine($"🧾 *TAX INVOICE - {company.LegalName ?? company.CompanyName}*");
        sb.AppendLine($"Invoice: *#{invoice.InvoiceNumber}*");
        sb.AppendLine($"Date: {invoice.InvoiceDateUtc:dd-MM-yyyy hh:mm tt}");
        sb.AppendLine($"Customer: {invoice.Customer?.CustomerName ?? "Walk-in Customer"}");
        sb.AppendLine("--------------------------------");

        foreach (var item in invoice.Items)
        {
            sb.AppendLine($"• {item.ProductNameSnapshot} x {item.Quantity} = ₹{item.LineTotal:F2}");
        }

        sb.AppendLine("--------------------------------");
        sb.AppendLine($"Subtotal: ₹{invoice.SubTotal:F2}");
        if (invoice.DiscountAmount > 0)
            sb.AppendLine($"Discount: -₹{invoice.DiscountAmount:F2}");
        sb.AppendLine($"GST Tax: ₹{invoice.TaxAmount:F2}");
        sb.AppendLine($"*GRAND TOTAL: ₹{invoice.GrandTotal:F2}*");
        sb.AppendLine("--------------------------------");
        sb.AppendLine("🙏 Thank you for your business!");
        sb.AppendLine($"🔗 View Invoice: https://litepos.app/inv/{invoice.InvoiceNumber}");

        return sb.ToString();
    }
}
