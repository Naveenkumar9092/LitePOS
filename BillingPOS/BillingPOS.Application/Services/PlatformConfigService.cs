using System.Net;
using System.Net.Http.Headers;
using System.Net.Mail;
using System.Text;
using System.Text.Json;
using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Constants;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Interfaces;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;

namespace BillingPOS.Application.Services;

public class PlatformConfigService : IPlatformConfigService
{
    private const string CacheKey = "platform_comm_config_v1";

    private readonly IRepository<PlatformCommunicationConfig> _configRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly ICurrentUserService _currentUserService;
    private readonly IDateTimeService _dateTimeService;
    private readonly IMemoryCache _cache;
    private readonly ILogger<PlatformConfigService> _logger;
    private readonly ISAdminMonitoringService? _monitoringService;

    private bool IsSAdmin => string.Equals(_currentUserService.Role, RoleConstants.SAdmin, StringComparison.OrdinalIgnoreCase);

    public PlatformConfigService(
        IRepository<PlatformCommunicationConfig> configRepository,
        IUnitOfWork unitOfWork,
        ICurrentUserService currentUserService,
        IDateTimeService dateTimeService,
        IMemoryCache cache,
        ILogger<PlatformConfigService> logger,
        ISAdminMonitoringService? monitoringService = null)
    {
        _configRepository = configRepository;
        _unitOfWork = unitOfWork;
        _currentUserService = currentUserService;
        _dateTimeService = dateTimeService;
        _cache = cache;
        _logger = logger;
        _monitoringService = monitoringService;
    }

    public async Task<ApiResponse<PlatformCommunicationConfigDto>> GetCommunicationConfigAsync(CancellationToken cancellationToken = default)
    {
        if (!IsSAdmin)
        {
            return ApiResponse<PlatformCommunicationConfigDto>.Fail("Platform communication settings are restricted to SAdmin.");
        }

        var entity = await _configRepository.Query().AsNoTracking().FirstOrDefaultAsync(cancellationToken)
            ?? BuildDefaultFromEnvironment();

        return ApiResponse<PlatformCommunicationConfigDto>.Ok(MapToDto(entity));
    }

    public async Task<ApiResponse<PlatformCommunicationConfigDto>> UpdateCommunicationConfigAsync(
        UpdatePlatformCommunicationConfigDto dto,
        CancellationToken cancellationToken = default)
    {
        if (!IsSAdmin)
        {
            return ApiResponse<PlatformCommunicationConfigDto>.Fail("Platform communication settings are restricted to SAdmin.");
        }

        if (dto.SmtpPort < 1 || dto.SmtpPort > 65535)
        {
            return ApiResponse<PlatformCommunicationConfigDto>.Fail("SMTP port must be between 1 and 65535.");
        }
        if (dto.OtpLength is not (4 or 6 or 8))
        {
            return ApiResponse<PlatformCommunicationConfigDto>.Fail("OTP length must be 4, 6, or 8 digits.");
        }
        if (dto.OtpExpiryMinutes < 2 || dto.OtpExpiryMinutes > 60)
        {
            return ApiResponse<PlatformCommunicationConfigDto>.Fail("OTP expiry must be between 2 and 60 minutes.");
        }
        if (dto.OtpMaxAttempts < 1 || dto.OtpMaxAttempts > 10)
        {
            return ApiResponse<PlatformCommunicationConfigDto>.Fail("OTP max attempts must be between 1 and 10.");
        }

        var allowedChannels = new[] { "Email", "Sms", "WhatsApp", "AllEnabled" };
        var primaryChannel = allowedChannels.FirstOrDefault(c => c.Equals(dto.OtpPrimaryChannel?.Trim(), StringComparison.OrdinalIgnoreCase)) ?? "Email";

        var entity = await _configRepository.Query().FirstOrDefaultAsync(cancellationToken);
        var isNew = entity == null;
        entity ??= new PlatformCommunicationConfig();

        entity.EmailEnabled = dto.EmailEnabled;
        entity.SmtpHost = TrimOrNull(dto.SmtpHost);
        entity.SmtpPort = dto.SmtpPort;
        entity.SmtpUseSsl = dto.SmtpUseSsl;
        entity.SmtpUsername = TrimOrNull(dto.SmtpUsername);
        if (dto.ClearSmtpPassword) entity.SmtpPassword = null;
        else if (!string.IsNullOrWhiteSpace(dto.SmtpPassword)) entity.SmtpPassword = dto.SmtpPassword.Trim();
        entity.SmtpFromEmail = TrimOrNull(dto.SmtpFromEmail);
        entity.SmtpFromName = TrimOrNull(dto.SmtpFromName) ?? "ListPos";

        entity.SmsEnabled = dto.SmsEnabled;
        entity.SmsProvider = string.IsNullOrWhiteSpace(dto.SmsProvider) ? "GenericHttp" : dto.SmsProvider.Trim();
        entity.SmsApiUrl = TrimOrNull(dto.SmsApiUrl);
        if (dto.ClearSmsApiKey) entity.SmsApiKey = null;
        else if (!string.IsNullOrWhiteSpace(dto.SmsApiKey)) entity.SmsApiKey = dto.SmsApiKey.Trim();
        if (dto.ClearSmsAuthToken) entity.SmsAuthToken = null;
        else if (!string.IsNullOrWhiteSpace(dto.SmsAuthToken)) entity.SmsAuthToken = dto.SmsAuthToken.Trim();
        entity.SmsSenderId = TrimOrNull(dto.SmsSenderId);
        entity.SmsTemplateId = TrimOrNull(dto.SmsTemplateId);

        entity.WhatsAppEnabled = dto.WhatsAppEnabled;
        entity.WhatsAppProvider = string.IsNullOrWhiteSpace(dto.WhatsAppProvider) ? "MetaCloud" : dto.WhatsAppProvider.Trim();
        entity.WhatsAppApiUrl = TrimOrNull(dto.WhatsAppApiUrl);
        if (dto.ClearWhatsAppAccessToken) entity.WhatsAppAccessToken = null;
        else if (!string.IsNullOrWhiteSpace(dto.WhatsAppAccessToken)) entity.WhatsAppAccessToken = dto.WhatsAppAccessToken.Trim();
        entity.WhatsAppPhoneNumberId = TrimOrNull(dto.WhatsAppPhoneNumberId);
        entity.WhatsAppOtpTemplateName = TrimOrNull(dto.WhatsAppOtpTemplateName);

        entity.OtpPrimaryChannel = primaryChannel;
        entity.OtpFallbackToEmail = dto.OtpFallbackToEmail;
        entity.OtpLength = dto.OtpLength;
        entity.OtpExpiryMinutes = dto.OtpExpiryMinutes;
        entity.OtpMaxAttempts = dto.OtpMaxAttempts;
        entity.OtpSubjectTemplate = string.IsNullOrWhiteSpace(dto.OtpSubjectTemplate)
            ? "Your ListPos Verification Code"
            : dto.OtpSubjectTemplate.Trim();

        entity.RazorpayEnabled = dto.RazorpayEnabled;
        entity.RazorpayKeyId = TrimOrNull(dto.RazorpayKeyId);
        if (dto.ClearRazorpayKeySecret) entity.RazorpayKeySecret = null;
        else if (!string.IsNullOrWhiteSpace(dto.RazorpayKeySecret)) entity.RazorpayKeySecret = dto.RazorpayKeySecret.Trim();
        if (dto.ClearRazorpayWebhookSecret) entity.RazorpayWebhookSecret = null;
        else if (!string.IsNullOrWhiteSpace(dto.RazorpayWebhookSecret)) entity.RazorpayWebhookSecret = dto.RazorpayWebhookSecret.Trim();

        entity.UpdatedAtUtc = _dateTimeService.UtcNow;
        entity.UpdatedBy = _currentUserService.Username ?? "SAdmin";

        if (isNew)
        {
            entity.CreatedAtUtc = _dateTimeService.UtcNow;
            entity.CreatedBy = _currentUserService.Username ?? "SAdmin";
            entity.IsActive = true;
            await _configRepository.AddAsync(entity, cancellationToken);
        }
        else
        {
            _configRepository.Update(entity);
        }

        await _unitOfWork.SaveChangesAsync(cancellationToken);
        _cache.Remove(CacheKey);

        if (_monitoringService != null)
        {
            var summary = JsonSerializer.Serialize(new
            {
                entity.EmailEnabled,
                entity.SmsEnabled,
                entity.SmsProvider,
                entity.WhatsAppEnabled,
                entity.WhatsAppProvider,
                entity.OtpPrimaryChannel,
                entity.OtpLength,
                entity.OtpExpiryMinutes,
                entity.RazorpayEnabled,
            });
            await _monitoringService.RecordAuditAsync(
                action: "UpdatePlatformCommunicationConfig",
                targetEntity: nameof(PlatformCommunicationConfig),
                targetId: entity.Id.ToString(),
                updatedValues: summary,
                cancellationToken: cancellationToken);
        }

        return ApiResponse<PlatformCommunicationConfigDto>.Ok(MapToDto(entity), "Platform communication and OTP setup saved.");
    }

    public async Task<ResolvedPlatformCommunicationSettings> ResolveEffectiveSettingsAsync(CancellationToken cancellationToken = default)
    {
        if (_cache.TryGetValue(CacheKey, out ResolvedPlatformCommunicationSettings? cached) && cached != null)
        {
            return cached;
        }

        var row = await _configRepository.Query().AsNoTracking().FirstOrDefaultAsync(cancellationToken);

        var smtpHost = FirstNonEmpty(row?.SmtpHost, Environment.GetEnvironmentVariable("SMTP_HOST"));
        var smtpPort = row?.SmtpPort > 0
            ? row.SmtpPort
            : (int.TryParse(Environment.GetEnvironmentVariable("SMTP_PORT"), out var envPort) && envPort > 0 ? envPort : 587);
        var smtpUser = FirstNonEmpty(row?.SmtpUsername, Environment.GetEnvironmentVariable("SMTP_USER"));
        var smtpPass = FirstNonEmpty(row?.SmtpPassword, Environment.GetEnvironmentVariable("SMTP_PASS"));
        var smtpFrom = FirstNonEmpty(row?.SmtpFromEmail, Environment.GetEnvironmentVariable("SMTP_FROM")) ?? smtpUser;
        var emailConfigured = (row == null || row.EmailEnabled) &&
                              !string.IsNullOrWhiteSpace(smtpHost) &&
                              !string.IsNullOrWhiteSpace(smtpFrom);

        var smsUrl = FirstNonEmpty(row?.SmsApiUrl, Environment.GetEnvironmentVariable("SMS_API_URL"));
        var smsKey = FirstNonEmpty(row?.SmsApiKey, Environment.GetEnvironmentVariable("SMS_API_KEY"));
        var smsToken = FirstNonEmpty(row?.SmsAuthToken, Environment.GetEnvironmentVariable("SMS_AUTH_TOKEN"));
        var smsSender = FirstNonEmpty(row?.SmsSenderId, Environment.GetEnvironmentVariable("SMS_SENDER_ID")) ?? "LISTPS";
        var smsTemplate = FirstNonEmpty(row?.SmsTemplateId, Environment.GetEnvironmentVariable("SMS_TEMPLATE_ID"));
        var smsConfigured = row?.SmsEnabled == true && !string.IsNullOrWhiteSpace(smsUrl);

        var waUrl = FirstNonEmpty(row?.WhatsAppApiUrl, Environment.GetEnvironmentVariable("WHATSAPP_API_URL"));
        var waToken = FirstNonEmpty(row?.WhatsAppAccessToken, Environment.GetEnvironmentVariable("WHATSAPP_ACCESS_TOKEN"));
        var waPhoneId = FirstNonEmpty(row?.WhatsAppPhoneNumberId, Environment.GetEnvironmentVariable("WHATSAPP_PHONE_NUMBER_ID"));
        var waTemplate = FirstNonEmpty(row?.WhatsAppOtpTemplateName, Environment.GetEnvironmentVariable("WHATSAPP_OTP_TEMPLATE"));
        var waConfigured = (row == null || row.WhatsAppEnabled) &&
                           !string.IsNullOrWhiteSpace(waUrl) &&
                           !string.IsNullOrWhiteSpace(waToken);

        var rzpKeyId = FirstNonEmpty(row?.RazorpayKeyId, Environment.GetEnvironmentVariable("SAAS_RAZORPAY_KEY_ID"));
        var rzpSecret = FirstNonEmpty(row?.RazorpayKeySecret, Environment.GetEnvironmentVariable("SAAS_RAZORPAY_KEY_SECRET"));
        var rzpWebhook = FirstNonEmpty(row?.RazorpayWebhookSecret, Environment.GetEnvironmentVariable("SAAS_RAZORPAY_WEBHOOK_SECRET"));

        var resolved = new ResolvedPlatformCommunicationSettings(
            EmailConfigured: emailConfigured,
            SmtpHost: smtpHost,
            SmtpPort: smtpPort,
            SmtpUseSsl: row?.SmtpUseSsl ?? true,
            SmtpUsername: smtpUser,
            SmtpPassword: smtpPass,
            SmtpFromEmail: smtpFrom,
            SmtpFromName: FirstNonEmpty(row?.SmtpFromName, "ListPos")!,
            SmsConfigured: smsConfigured,
            SmsProvider: row?.SmsProvider ?? "GenericHttp",
            SmsApiUrl: smsUrl,
            SmsApiKey: smsKey,
            SmsAuthToken: smsToken,
            SmsSenderId: smsSender,
            SmsTemplateId: smsTemplate,
            WhatsAppConfigured: waConfigured,
            WhatsAppProvider: row?.WhatsAppProvider ?? "MetaCloud",
            WhatsAppApiUrl: waUrl,
            WhatsAppAccessToken: waToken,
            WhatsAppPhoneNumberId: waPhoneId,
            WhatsAppOtpTemplateName: waTemplate,
            OtpPrimaryChannel: row?.OtpPrimaryChannel ?? "Email",
            OtpFallbackToEmail: row?.OtpFallbackToEmail ?? true,
            OtpLength: row?.OtpLength > 0 ? row.OtpLength : 6,
            OtpExpiryMinutes: row?.OtpExpiryMinutes > 0 ? row.OtpExpiryMinutes : 10,
            OtpMaxAttempts: row?.OtpMaxAttempts > 0 ? row.OtpMaxAttempts : 5,
            OtpSubjectTemplate: row?.OtpSubjectTemplate ?? "Your ListPos Verification Code",
            RazorpayEnabled: row?.RazorpayEnabled ?? (!string.IsNullOrWhiteSpace(rzpKeyId) && !string.IsNullOrWhiteSpace(rzpSecret)),
            RazorpayKeyId: rzpKeyId,
            RazorpayKeySecret: rzpSecret,
            RazorpayWebhookSecret: rzpWebhook);

        _cache.Set(CacheKey, resolved, TimeSpan.FromMinutes(5));
        return resolved;
    }

    public async Task<ApiResponse<TestPlatformCommunicationResultDto>> SendTestCommunicationAsync(
        TestPlatformCommunicationDto dto,
        CancellationToken cancellationToken = default)
    {
        if (!IsSAdmin)
        {
            return ApiResponse<TestPlatformCommunicationResultDto>.Fail("Platform test communication is restricted to SAdmin.");
        }

        if (string.IsNullOrWhiteSpace(dto.Recipient))
        {
            return ApiResponse<TestPlatformCommunicationResultDto>.Fail("A test recipient email or mobile number is required.");
        }

        var settings = await ResolveEffectiveSettingsAsync(cancellationToken);
        var recipient = dto.Recipient.Trim();
        var channel = dto.Channel?.Trim() ?? "Email";
        var sampleOtp = "123456";
        var customMsg = string.IsNullOrWhiteSpace(dto.Message)
            ? $"ListPos Test Message: Your verification code is {sampleOtp}. Valid for {settings.OtpExpiryMinutes} minutes."
            : dto.Message.Trim();

        if (channel.Equals("Email", StringComparison.OrdinalIgnoreCase))
        {
            var res = await SendEmailInternalAsync(settings, recipient, settings.OtpSubjectTemplate, BuildOtpEmailHtml(sampleOtp, settings.OtpExpiryMinutes, customMsg), cancellationToken);
            return res.Success
                ? ApiResponse<TestPlatformCommunicationResultDto>.Ok(res, res.Message)
                : ApiResponse<TestPlatformCommunicationResultDto>.Fail(res.Message);
        }

        if (channel.Equals("Sms", StringComparison.OrdinalIgnoreCase))
        {
            var res = await SendSmsInternalAsync(settings, recipient, customMsg, sampleOtp, cancellationToken);
            return res.Success
                ? ApiResponse<TestPlatformCommunicationResultDto>.Ok(res, res.Message)
                : ApiResponse<TestPlatformCommunicationResultDto>.Fail(res.Message);
        }

        if (channel.Equals("WhatsApp", StringComparison.OrdinalIgnoreCase))
        {
            var res = await SendWhatsAppInternalAsync(settings, recipient, customMsg, sampleOtp, cancellationToken);
            return res.Success
                ? ApiResponse<TestPlatformCommunicationResultDto>.Ok(res, res.Message)
                : ApiResponse<TestPlatformCommunicationResultDto>.Fail(res.Message);
        }

        return ApiResponse<TestPlatformCommunicationResultDto>.Fail("Unsupported channel. Choose Email, Sms, or WhatsApp.");
    }

    public async Task<ApiResponse<TestPlatformCommunicationResultDto>> SendOtpMessageAsync(
        string email,
        string mobileNumber,
        string otp,
        int expiryMinutes,
        string? primaryChannelOverride = null,
        CancellationToken cancellationToken = default)
    {
        var settings = await ResolveEffectiveSettingsAsync(cancellationToken);
        var effectiveExpiry = expiryMinutes > 0 ? expiryMinutes : settings.OtpExpiryMinutes;
        var channel = !string.IsNullOrWhiteSpace(primaryChannelOverride)
            ? primaryChannelOverride.Trim()
            : settings.OtpPrimaryChannel;

        var messageText = $"Your ListPos verification code is {otp}. Valid for {effectiveExpiry} minutes. Do not share this code.";
        var htmlBody = BuildOtpEmailHtml(otp, effectiveExpiry, null);

        var attempts = new List<TestPlatformCommunicationResultDto>();

        if (channel.Equals("AllEnabled", StringComparison.OrdinalIgnoreCase))
        {
            if (settings.EmailConfigured) attempts.Add(await SendEmailInternalAsync(settings, email, settings.OtpSubjectTemplate, htmlBody, cancellationToken));
            if (settings.SmsConfigured) attempts.Add(await SendSmsInternalAsync(settings, mobileNumber, messageText, otp, cancellationToken));
            if (settings.WhatsAppConfigured) attempts.Add(await SendWhatsAppInternalAsync(settings, mobileNumber, messageText, otp, cancellationToken));
        }
        else if (channel.Equals("Sms", StringComparison.OrdinalIgnoreCase))
        {
            attempts.Add(await SendSmsInternalAsync(settings, mobileNumber, messageText, otp, cancellationToken));
            if (!attempts.Any(a => a.Success) && settings.OtpFallbackToEmail && settings.EmailConfigured)
            {
                attempts.Add(await SendEmailInternalAsync(settings, email, settings.OtpSubjectTemplate, htmlBody, cancellationToken));
            }
        }
        else if (channel.Equals("WhatsApp", StringComparison.OrdinalIgnoreCase))
        {
            attempts.Add(await SendWhatsAppInternalAsync(settings, mobileNumber, messageText, otp, cancellationToken));
            if (!attempts.Any(a => a.Success) && settings.OtpFallbackToEmail && settings.EmailConfigured)
            {
                attempts.Add(await SendEmailInternalAsync(settings, email, settings.OtpSubjectTemplate, htmlBody, cancellationToken));
            }
        }
        else
        {
            attempts.Add(await SendEmailInternalAsync(settings, email, settings.OtpSubjectTemplate, htmlBody, cancellationToken));
        }

        var succeeded = attempts.Where(a => a.Success).ToList();
        if (succeeded.Count > 0)
        {
            var channelsUsed = string.Join(", ", succeeded.Select(s => s.Channel));
            return ApiResponse<TestPlatformCommunicationResultDto>.Ok(
                new TestPlatformCommunicationResultDto(true, channelsUsed, email, $"OTP sent via {channelsUsed}."));
        }

        var errorSummary = attempts.Count > 0
            ? string.Join(" | ", attempts.Select(a => $"{a.Channel}: {a.Message}"))
            : "No OTP delivery provider (Email, SMS, or WhatsApp) is enabled.";
        return ApiResponse<TestPlatformCommunicationResultDto>.Fail(errorSummary);
    }

    private async Task<TestPlatformCommunicationResultDto> SendEmailInternalAsync(
        ResolvedPlatformCommunicationSettings settings,
        string recipient,
        string subject,
        string htmlBody,
        CancellationToken cancellationToken)
    {
        if (!settings.EmailConfigured || string.IsNullOrWhiteSpace(settings.SmtpHost) || string.IsNullOrWhiteSpace(settings.SmtpFromEmail))
        {
            return new TestPlatformCommunicationResultDto(false, "Email", recipient, "Email/SMTP is not enabled or missing Host/From Email.");
        }

        try
        {
            using var client = new SmtpClient(settings.SmtpHost, settings.SmtpPort)
            {
                EnableSsl = settings.SmtpUseSsl,
                Credentials = !string.IsNullOrWhiteSpace(settings.SmtpUsername)
                    ? new NetworkCredential(settings.SmtpUsername, settings.SmtpPassword)
                    : CredentialCache.DefaultNetworkCredentials
            };
            var fromAddress = new MailAddress(settings.SmtpFromEmail, settings.SmtpFromName);
            var toAddress = new MailAddress(recipient);
            using var mail = new MailMessage(fromAddress, toAddress)
            {
                Subject = subject,
                Body = htmlBody,
                IsBodyHtml = true
            };
            await client.SendMailAsync(mail, cancellationToken);
            return new TestPlatformCommunicationResultDto(true, "Email", recipient, $"Email dispatched cleanly to {recipient}.");
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "SMTP email delivery failed for {Recipient}", recipient);
            return new TestPlatformCommunicationResultDto(false, "Email", recipient, $"SMTP delivery failed: {ex.Message}");
        }
    }

    private async Task<TestPlatformCommunicationResultDto> SendSmsInternalAsync(
        ResolvedPlatformCommunicationSettings settings,
        string mobileNumber,
        string messageText,
        string otp,
        CancellationToken cancellationToken)
    {
        if (!settings.SmsConfigured || string.IsNullOrWhiteSpace(settings.SmsApiUrl))
        {
            return new TestPlatformCommunicationResultDto(false, "Sms", mobileNumber, "SMS gateway is not enabled or missing API URL.");
        }

        try
        {
            using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
            HttpResponseMessage response;

            if (settings.SmsProvider.Equals("Msg91", StringComparison.OrdinalIgnoreCase))
            {
                if (!string.IsNullOrWhiteSpace(settings.SmsApiKey))
                    http.DefaultRequestHeaders.TryAddWithoutValidation("authkey", settings.SmsApiKey);
                var payload = JsonSerializer.Serialize(new
                {
                    template_id = settings.SmsTemplateId,
                    sender = settings.SmsSenderId,
                    short_url = "0",
                    mobiles = mobileNumber,
                    var1 = otp,
                    message = messageText
                });
                using var content = new StringContent(payload, Encoding.UTF8, "application/json");
                response = await http.PostAsync(settings.SmsApiUrl, content, cancellationToken);
            }
            else if (settings.SmsProvider.Equals("Twilio", StringComparison.OrdinalIgnoreCase))
            {
                var authBytes = Encoding.ASCII.GetBytes($"{settings.SmsApiKey}:{settings.SmsAuthToken}");
                http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Basic", Convert.ToBase64String(authBytes));
                using var form = new FormUrlEncodedContent(new[]
                {
                    new KeyValuePair<string, string>("To", mobileNumber),
                    new KeyValuePair<string, string>("From", settings.SmsSenderId ?? ""),
                    new KeyValuePair<string, string>("Body", messageText),
                });
                response = await http.PostAsync(settings.SmsApiUrl, form, cancellationToken);
            }
            else if (settings.SmsProvider.Equals("Fast2Sms", StringComparison.OrdinalIgnoreCase))
            {
                if (!string.IsNullOrWhiteSpace(settings.SmsApiKey))
                    http.DefaultRequestHeaders.TryAddWithoutValidation("authorization", settings.SmsApiKey);
                var payload = JsonSerializer.Serialize(new
                {
                    route = "otp",
                    variables_values = otp,
                    numbers = mobileNumber,
                    sender_id = settings.SmsSenderId
                });
                using var content = new StringContent(payload, Encoding.UTF8, "application/json");
                response = await http.PostAsync(settings.SmsApiUrl, content, cancellationToken);
            }
            else
            {
                if (!string.IsNullOrWhiteSpace(settings.SmsApiKey))
                    http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", settings.SmsApiKey);
                var payload = JsonSerializer.Serialize(new
                {
                    to = mobileNumber,
                    senderId = settings.SmsSenderId,
                    templateId = settings.SmsTemplateId,
                    otp,
                    message = messageText
                });
                using var content = new StringContent(payload, Encoding.UTF8, "application/json");
                response = await http.PostAsync(settings.SmsApiUrl, content, cancellationToken);
            }

            var body = await response.Content.ReadAsStringAsync(cancellationToken);
            if (!response.IsSuccessStatusCode)
            {
                return new TestPlatformCommunicationResultDto(false, "Sms", mobileNumber, $"SMS provider returned {(int)response.StatusCode}.", body);
            }

            return new TestPlatformCommunicationResultDto(true, "Sms", mobileNumber, $"SMS dispatched via {settings.SmsProvider}.", body);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "SMS dispatch failed for {Mobile}", mobileNumber);
            return new TestPlatformCommunicationResultDto(false, "Sms", mobileNumber, $"SMS dispatch failed: {ex.Message}");
        }
    }

    private async Task<TestPlatformCommunicationResultDto> SendWhatsAppInternalAsync(
        ResolvedPlatformCommunicationSettings settings,
        string mobileNumber,
        string messageText,
        string otp,
        CancellationToken cancellationToken)
    {
        if (!settings.WhatsAppConfigured || string.IsNullOrWhiteSpace(settings.WhatsAppApiUrl) || string.IsNullOrWhiteSpace(settings.WhatsAppAccessToken))
        {
            return new TestPlatformCommunicationResultDto(false, "WhatsApp", mobileNumber, "WhatsApp Business API is not enabled or missing API URL/Access Token.");
        }

        try
        {
            using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
            http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", settings.WhatsAppAccessToken);

            object payloadObj = !string.IsNullOrWhiteSpace(settings.WhatsAppOtpTemplateName) &&
                                settings.WhatsAppProvider.Equals("MetaCloud", StringComparison.OrdinalIgnoreCase)
                ? new
                {
                    messaging_product = "whatsapp",
                    to = mobileNumber,
                    type = "template",
                    template = new
                    {
                        name = settings.WhatsAppOtpTemplateName,
                        language = new { code = "en_US" },
                        components = new[]
                        {
                            new
                            {
                                type = "body",
                                parameters = new[] { new { type = "text", text = otp } }
                            }
                        }
                    }
                }
                : new
                {
                    messaging_product = "whatsapp",
                    to = mobileNumber,
                    type = "text",
                    text = new { body = messageText }
                };

            var payload = JsonSerializer.Serialize(payloadObj);
            using var content = new StringContent(payload, Encoding.UTF8, "application/json");
            using var response = await http.PostAsync(settings.WhatsAppApiUrl, content, cancellationToken);
            var body = await response.Content.ReadAsStringAsync(cancellationToken);

            if (!response.IsSuccessStatusCode)
            {
                return new TestPlatformCommunicationResultDto(false, "WhatsApp", mobileNumber, $"WhatsApp API returned {(int)response.StatusCode}.", body);
            }

            return new TestPlatformCommunicationResultDto(true, "WhatsApp", mobileNumber, $"WhatsApp message sent via {settings.WhatsAppProvider}.", body);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "WhatsApp dispatch failed for {Mobile}", mobileNumber);
            return new TestPlatformCommunicationResultDto(false, "WhatsApp", mobileNumber, $"WhatsApp dispatch failed: {ex.Message}");
        }
    }

    private static string BuildOtpEmailHtml(string otp, int expiryMinutes, string? customNote)
    {
        var noteHtml = string.IsNullOrWhiteSpace(customNote)
            ? $"<p style=\"color:#475569;font-size:14px;\">Use the verification code below to complete your ListPos onboarding. It expires in <strong>{expiryMinutes} minutes</strong>.</p>"
            : $"<p style=\"color:#475569;font-size:14px;\">{WebUtility.HtmlEncode(customNote)}</p>";

        return $@"
<div style=""font-family:Segoe UI,Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:12px;"">
  <h2 style=""margin:0 0 8px;color:#0f172a;"">ListPos Verification</h2>
  {noteHtml}
  <div style=""margin:20px 0;padding:16px;background:#f0fdfa;border:1px dashed #0d9488;border-radius:8px;text-align:center;font-size:28px;font-weight:700;letter-spacing:6px;color:#0f766e;"">
    {WebUtility.HtmlEncode(otp)}
  </div>
  <p style=""color:#64748b;font-size:12px;margin:0;"">If you did not request this code, please ignore this email.</p>
</div>";
    }

    private static PlatformCommunicationConfig BuildDefaultFromEnvironment()
    {
        var smtpHost = Environment.GetEnvironmentVariable("SMTP_HOST");
        var smtpFrom = Environment.GetEnvironmentVariable("SMTP_FROM");
        var waUrl = Environment.GetEnvironmentVariable("WHATSAPP_API_URL");
        var waToken = Environment.GetEnvironmentVariable("WHATSAPP_ACCESS_TOKEN");
        var smsUrl = Environment.GetEnvironmentVariable("SMS_API_URL");
        var smsKey = Environment.GetEnvironmentVariable("SMS_API_KEY");
        var rzpId = Environment.GetEnvironmentVariable("SAAS_RAZORPAY_KEY_ID");
        var rzpSecret = Environment.GetEnvironmentVariable("SAAS_RAZORPAY_KEY_SECRET");
        var rzpWebhook = Environment.GetEnvironmentVariable("SAAS_RAZORPAY_WEBHOOK_SECRET");

        return new PlatformCommunicationConfig
        {
            EmailEnabled = !string.IsNullOrWhiteSpace(smtpHost) && !string.IsNullOrWhiteSpace(smtpFrom),
            SmtpHost = smtpHost,
            SmtpPort = int.TryParse(Environment.GetEnvironmentVariable("SMTP_PORT"), out var p) && p > 0 ? p : 587,
            SmtpUseSsl = true,
            SmtpUsername = Environment.GetEnvironmentVariable("SMTP_USER"),
            SmtpPassword = Environment.GetEnvironmentVariable("SMTP_PASS"),
            SmtpFromEmail = smtpFrom,
            SmtpFromName = "ListPos",
            SmsEnabled = !string.IsNullOrWhiteSpace(smsUrl),
            SmsApiUrl = smsUrl,
            SmsApiKey = smsKey,
            SmsSenderId = Environment.GetEnvironmentVariable("SMS_SENDER_ID") ?? "LISTPS",
            WhatsAppEnabled = !string.IsNullOrWhiteSpace(waUrl) && !string.IsNullOrWhiteSpace(waToken),
            WhatsAppApiUrl = waUrl,
            WhatsAppAccessToken = waToken,
            RazorpayEnabled = !string.IsNullOrWhiteSpace(rzpId) && !string.IsNullOrWhiteSpace(rzpSecret),
            RazorpayKeyId = rzpId,
            RazorpayKeySecret = rzpSecret,
            RazorpayWebhookSecret = rzpWebhook
        };
    }

    private static PlatformCommunicationConfigDto MapToDto(PlatformCommunicationConfig e) => new(
        EmailEnabled: e.EmailEnabled,
        SmtpHost: e.SmtpHost,
        SmtpPort: e.SmtpPort,
        SmtpUseSsl: e.SmtpUseSsl,
        SmtpUsername: e.SmtpUsername,
        HasSmtpPassword: !string.IsNullOrWhiteSpace(e.SmtpPassword),
        SmtpPasswordMasked: MaskSecret(e.SmtpPassword),
        SmtpFromEmail: e.SmtpFromEmail,
        SmtpFromName: e.SmtpFromName,
        SmsEnabled: e.SmsEnabled,
        SmsProvider: e.SmsProvider,
        SmsApiUrl: e.SmsApiUrl,
        HasSmsApiKey: !string.IsNullOrWhiteSpace(e.SmsApiKey),
        SmsApiKeyMasked: MaskSecret(e.SmsApiKey),
        HasSmsAuthToken: !string.IsNullOrWhiteSpace(e.SmsAuthToken),
        SmsAuthTokenMasked: MaskSecret(e.SmsAuthToken),
        SmsSenderId: e.SmsSenderId,
        SmsTemplateId: e.SmsTemplateId,
        WhatsAppEnabled: e.WhatsAppEnabled,
        WhatsAppProvider: e.WhatsAppProvider,
        WhatsAppApiUrl: e.WhatsAppApiUrl,
        HasWhatsAppAccessToken: !string.IsNullOrWhiteSpace(e.WhatsAppAccessToken),
        WhatsAppAccessTokenMasked: MaskSecret(e.WhatsAppAccessToken),
        WhatsAppPhoneNumberId: e.WhatsAppPhoneNumberId,
        WhatsAppOtpTemplateName: e.WhatsAppOtpTemplateName,
        OtpPrimaryChannel: e.OtpPrimaryChannel,
        OtpFallbackToEmail: e.OtpFallbackToEmail,
        OtpLength: e.OtpLength,
        OtpExpiryMinutes: e.OtpExpiryMinutes,
        OtpMaxAttempts: e.OtpMaxAttempts,
        OtpSubjectTemplate: e.OtpSubjectTemplate,
        RazorpayEnabled: e.RazorpayEnabled,
        RazorpayKeyId: e.RazorpayKeyId,
        HasRazorpayKeySecret: !string.IsNullOrWhiteSpace(e.RazorpayKeySecret),
        RazorpayKeySecretMasked: MaskSecret(e.RazorpayKeySecret),
        HasRazorpayWebhookSecret: !string.IsNullOrWhiteSpace(e.RazorpayWebhookSecret),
        RazorpayWebhookSecretMasked: MaskSecret(e.RazorpayWebhookSecret),
        UpdatedAtUtc: e.UpdatedAtUtc,
        UpdatedBy: e.UpdatedBy);

    private static string? MaskSecret(string? secret)
    {
        if (string.IsNullOrWhiteSpace(secret)) return null;
        var s = secret.Trim();
        return s.Length <= 4 ? new string('•', s.Length) : $"••••{s[^4..]}";
    }

    private static string? TrimOrNull(string? v) => string.IsNullOrWhiteSpace(v) ? null : v.Trim();
    private static string? FirstNonEmpty(string? a, string? b) => !string.IsNullOrWhiteSpace(a) ? a.Trim() : (!string.IsNullOrWhiteSpace(b) ? b.Trim() : null);
}
