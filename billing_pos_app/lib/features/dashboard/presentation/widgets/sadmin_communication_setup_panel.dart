import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "../../../../core/theme/app_colors.dart";
import "../../../../shared/widgets/app_toast.dart";
import "../../../saas/data/saas_repository.dart";
import "../../../saas/models/saas_models.dart";

class SAdminCommunicationSetupPanel extends ConsumerStatefulWidget {
  const SAdminCommunicationSetupPanel({super.key});

  @override
  ConsumerState<SAdminCommunicationSetupPanel> createState() =>
      _SAdminCommunicationSetupPanelState();
}

class _SAdminCommunicationSetupPanelState
    extends ConsumerState<SAdminCommunicationSetupPanel> {
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _testingChannel;
  String? _error;

  PlatformCommunicationConfigModel _config = PlatformCommunicationConfigModel.defaults();

  // Toggles & Dropdowns
  bool _emailEnabled = false;
  bool _smtpUseSsl = true;
  bool _smsEnabled = false;
  String _smsProvider = "GenericHttp";
  bool _whatsAppEnabled = false;
  String _whatsAppProvider = "MetaCloud";
  String _otpPrimaryChannel = "Email";
  bool _otpFallbackToEmail = true;
  int _otpLength = 6;
  bool _razorpayEnabled = false;

  // Secret visibility toggles
  bool _showSmtpPass = false;
  bool _showSmsKey = false;
  bool _showSmsToken = false;
  bool _showWaToken = false;
  bool _showRzpSecret = false;
  bool _showRzpWebhook = false;

  // Email controllers
  final _smtpHostCtrl = TextEditingController();
  final _smtpPortCtrl = TextEditingController(text: "587");
  final _smtpUserCtrl = TextEditingController();
  final _smtpPassCtrl = TextEditingController();
  final _smtpFromEmailCtrl = TextEditingController();
  final _smtpFromNameCtrl = TextEditingController(text: "ListPos");

  // SMS controllers
  final _smsApiUrlCtrl = TextEditingController();
  final _smsApiKeyCtrl = TextEditingController();
  final _smsAuthTokenCtrl = TextEditingController();
  final _smsSenderIdCtrl = TextEditingController();
  final _smsTemplateIdCtrl = TextEditingController();

  // WhatsApp controllers
  final _waApiUrlCtrl = TextEditingController();
  final _waAccessTokenCtrl = TextEditingController();
  final _waPhoneIdCtrl = TextEditingController();
  final _waTemplateNameCtrl = TextEditingController();

  // OTP Policy controllers
  final _otpExpiryCtrl = TextEditingController(text: "10");
  final _otpAttemptsCtrl = TextEditingController(text: "5");
  final _otpSubjectCtrl = TextEditingController(text: "Your ListPos Verification Code");

  // Razorpay controllers
  final _rzpKeyIdCtrl = TextEditingController();
  final _rzpSecretCtrl = TextEditingController();
  final _rzpWebhookCtrl = TextEditingController();

  // Test recipients
  final _testEmailCtrl = TextEditingController();
  final _testSmsCtrl = TextEditingController();
  final _testWaCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    for (final c in [
      _smtpHostCtrl,
      _smtpPortCtrl,
      _smtpUserCtrl,
      _smtpPassCtrl,
      _smtpFromEmailCtrl,
      _smtpFromNameCtrl,
      _smsApiUrlCtrl,
      _smsApiKeyCtrl,
      _smsAuthTokenCtrl,
      _smsSenderIdCtrl,
      _smsTemplateIdCtrl,
      _waApiUrlCtrl,
      _waAccessTokenCtrl,
      _waPhoneIdCtrl,
      _waTemplateNameCtrl,
      _otpExpiryCtrl,
      _otpAttemptsCtrl,
      _otpSubjectCtrl,
      _rzpKeyIdCtrl,
      _rzpSecretCtrl,
      _rzpWebhookCtrl,
      _testEmailCtrl,
      _testSmsCtrl,
      _testWaCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadConfig() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cfg = await ref.read(saasRepositoryProvider).getCommunicationConfig();
      if (!mounted) return;
      _applyConfigToForm(cfg);
      setState(() {
        _loading = false;
        _dirty = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceAll("Exception: ", "");
      });
    }
  }

  void _applyConfigToForm(PlatformCommunicationConfigModel cfg) {
    _config = cfg;
    _emailEnabled = cfg.emailEnabled;
    _smtpUseSsl = cfg.smtpUseSsl;
    _smtpHostCtrl.text = cfg.smtpHost ?? "";
    _smtpPortCtrl.text = cfg.smtpPort.toString();
    _smtpUserCtrl.text = cfg.smtpUsername ?? "";
    _smtpPassCtrl.clear();
    _smtpFromEmailCtrl.text = cfg.smtpFromEmail ?? "";
    _smtpFromNameCtrl.text = cfg.smtpFromName ?? "ListPos";

    _smsEnabled = cfg.smsEnabled;
    _smsProvider = cfg.smsProvider;
    _smsApiUrlCtrl.text = cfg.smsApiUrl ?? "";
    _smsApiKeyCtrl.clear();
    _smsAuthTokenCtrl.clear();
    _smsSenderIdCtrl.text = cfg.smsSenderId ?? "";
    _smsTemplateIdCtrl.text = cfg.smsTemplateId ?? "";

    _whatsAppEnabled = cfg.whatsAppEnabled;
    _whatsAppProvider = cfg.whatsAppProvider;
    _waApiUrlCtrl.text = cfg.whatsAppApiUrl ?? "";
    _waAccessTokenCtrl.clear();
    _waPhoneIdCtrl.text = cfg.whatsAppPhoneNumberId ?? "";
    _waTemplateNameCtrl.text = cfg.whatsAppOtpTemplateName ?? "";

    _otpPrimaryChannel = cfg.otpPrimaryChannel;
    _otpFallbackToEmail = cfg.otpFallbackToEmail;
    _otpLength = cfg.otpLength;
    _otpExpiryCtrl.text = cfg.otpExpiryMinutes.toString();
    _otpAttemptsCtrl.text = cfg.otpMaxAttempts.toString();
    _otpSubjectCtrl.text = cfg.otpSubjectTemplate;

    _razorpayEnabled = cfg.razorpayEnabled;
    _rzpKeyIdCtrl.text = cfg.razorpayKeyId ?? "";
    _rzpSecretCtrl.clear();
    _rzpWebhookCtrl.clear();
  }

  Future<void> _saveConfig() async {
    setState(() => _saving = true);
    try {
      final payload = {
        "emailEnabled": _emailEnabled,
        "smtpHost": _smtpHostCtrl.text.trim(),
        "smtpPort": int.tryParse(_smtpPortCtrl.text.trim()) ?? 587,
        "smtpUseSsl": _smtpUseSsl,
        "smtpUsername": _smtpUserCtrl.text.trim(),
        "smtpPassword": _smtpPassCtrl.text.trim().isEmpty ? null : _smtpPassCtrl.text.trim(),
        "smtpFromEmail": _smtpFromEmailCtrl.text.trim(),
        "smtpFromName": _smtpFromNameCtrl.text.trim(),
        "smsEnabled": _smsEnabled,
        "smsProvider": _smsProvider,
        "smsApiUrl": _smsApiUrlCtrl.text.trim(),
        "smsApiKey": _smsApiKeyCtrl.text.trim().isEmpty ? null : _smsApiKeyCtrl.text.trim(),
        "smsAuthToken": _smsAuthTokenCtrl.text.trim().isEmpty ? null : _smsAuthTokenCtrl.text.trim(),
        "smsSenderId": _smsSenderIdCtrl.text.trim(),
        "smsTemplateId": _smsTemplateIdCtrl.text.trim(),
        "whatsAppEnabled": _whatsAppEnabled,
        "whatsAppProvider": _whatsAppProvider,
        "whatsAppApiUrl": _waApiUrlCtrl.text.trim(),
        "whatsAppAccessToken": _waAccessTokenCtrl.text.trim().isEmpty ? null : _waAccessTokenCtrl.text.trim(),
        "whatsAppPhoneNumberId": _waPhoneIdCtrl.text.trim(),
        "whatsAppOtpTemplateName": _waTemplateNameCtrl.text.trim(),
        "otpPrimaryChannel": _otpPrimaryChannel,
        "otpFallbackToEmail": _otpFallbackToEmail,
        "otpLength": _otpLength,
        "otpExpiryMinutes": int.tryParse(_otpExpiryCtrl.text.trim()) ?? 10,
        "otpMaxAttempts": int.tryParse(_otpAttemptsCtrl.text.trim()) ?? 5,
        "otpSubjectTemplate": _otpSubjectCtrl.text.trim(),
        "razorpayEnabled": _razorpayEnabled,
        "razorpayKeyId": _rzpKeyIdCtrl.text.trim(),
        "razorpayKeySecret": _rzpSecretCtrl.text.trim().isEmpty ? null : _rzpSecretCtrl.text.trim(),
        "razorpayWebhookSecret": _rzpWebhookCtrl.text.trim().isEmpty ? null : _rzpWebhookCtrl.text.trim(),
      };
      final saved = await ref.read(saasRepositoryProvider).updateCommunicationConfig(payload);
      if (!mounted) return;
      _applyConfigToForm(saved);
      setState(() {
        _saving = false;
        _dirty = false;
      });
      AppToast.showSuccess(context, "Platform messaging, OTP & payment setup saved.");
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.showError(context, e.toString().replaceAll("Exception: ", ""));
    }
  }

  Future<void> _sendTest(String channel, String recipient) async {
    final target = recipient.trim();
    if (target.isEmpty) {
      AppToast.showError(context, "Enter a test recipient for $channel first.");
      return;
    }
    if (_dirty) {
      await _saveConfig();
    }
    setState(() => _testingChannel = channel);
    try {
      final msg = await ref.read(saasRepositoryProvider).testCommunicationChannel(
            channel: channel,
            recipient: target,
          );
      if (!mounted) return;
      AppToast.showSuccess(context, msg);
    } catch (e) {
      if (!mounted) return;
      AppToast.showError(context, e.toString().replaceAll("Exception: ", ""));
    } finally {
      if (mounted) setState(() => _testingChannel = null);
    }
  }

  void _markDirty([VoidCallback? fn]) {
    setState(() {
      fn?.call();
      _dirty = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: AppColors.error)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _loadConfig,
              icon: const Icon(Icons.refresh),
              label: const Text("Retry"),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        _buildTopActionBar(),
        const SizedBox(height: 12),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 980;
                final cards = [
                  _buildOtpPolicyCard(),
                  _buildEmailCard(),
                  _buildSmsCard(),
                  _buildWhatsAppCard(),
                  _buildRazorpayCard(),
                ];

                if (!isWide) {
                  return Column(
                    children: cards
                        .map((c) => Padding(padding: const EdgeInsets.only(bottom: 14), child: c))
                        .toList(),
                  );
                }

                final colWidth = (constraints.maxWidth - 16) / 2;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildOtpPolicyCard(),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: colWidth, child: _buildEmailCard()),
                        const SizedBox(width: 16),
                        SizedBox(width: colWidth, child: _buildSmsCard()),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: colWidth, child: _buildWhatsAppCard()),
                        const SizedBox(width: 16),
                        SizedBox(width: colWidth, child: _buildRazorpayCard()),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopActionBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.outlineLight),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _statusPill("Email OTP", _emailEnabled, Icons.email_outlined),
              _statusPill("SMS", _smsEnabled, Icons.sms_outlined),
              _statusPill("WhatsApp", _whatsAppEnabled, Icons.chat_outlined),
              _statusPill("Razorpay", _razorpayEnabled, Icons.payments_outlined),
            ],
          ),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_dirty)
                const Text(
                  "Unsaved changes",
                  style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600, fontSize: 12),
                ),
              if (_config.updatedAtUtc != null)
                Text(
                  "Updated by ${_config.updatedBy ?? 'SAdmin'}",
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              OutlinedButton.icon(
                onPressed: _saving ? null : _loadConfig,
                icon: const Icon(Icons.restore, size: 18),
                label: const Text("Reload"),
              ),
              ElevatedButton.icon(
                key: const Key("save_platform_setup_btn"),
                onPressed: _saving ? null : _saveConfig,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                icon: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_outlined, size: 18),
                label: Text(_saving ? "Saving..." : "Save Setup"),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String label, bool enabled, IconData icon) {
    final fg = enabled ? AppColors.success : AppColors.textSecondary;
    final bg = enabled ? AppColors.successContainer : AppColors.backgroundLight;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            "$label: ${enabled ? 'ON' : 'OFF'}",
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    bool? switchValue,
    ValueChanged<bool>? onSwitchChanged,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.outlineLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: AppColors.primaryDark, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                if (switchValue != null && onSwitchChanged != null)
                  Switch(
                    value: switchValue,
                    activeTrackColor: AppColors.primary,
                    onChanged: onSwitchChanged,
                  ),
              ],
            ),
            const Divider(height: 22),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildOtpPolicyCard() {
    return _buildSectionCard(
      title: "OTP Policy & Channel Routing",
      subtitle: "Configure registration verification OTP delivery channel, digit length, and expiry.",
      icon: Icons.verified_user_outlined,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 230,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _otpPrimaryChannel,
                decoration: const InputDecoration(labelText: "Primary OTP Channel", border: OutlineInputBorder(), isDense: true),
                items: const [
                  DropdownMenuItem(value: "Email", child: Text("Email Only")),
                  DropdownMenuItem(value: "Sms", child: Text("SMS Only")),
                  DropdownMenuItem(value: "WhatsApp", child: Text("WhatsApp Only")),
                  DropdownMenuItem(value: "AllEnabled", child: Text("All Enabled Channels")),
                ],
                onChanged: (v) => _markDirty(() => _otpPrimaryChannel = v ?? "Email"),
              ),
            ),
            SizedBox(
              width: 150,
              child: DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _otpLength,
                decoration: const InputDecoration(labelText: "OTP Digits", border: OutlineInputBorder(), isDense: true),
                items: const [
                  DropdownMenuItem(value: 4, child: Text("4 Digits")),
                  DropdownMenuItem(value: 6, child: Text("6 Digits")),
                  DropdownMenuItem(value: 8, child: Text("8 Digits")),
                ],
                onChanged: (v) => _markDirty(() => _otpLength = v ?? 6),
              ),
            ),
            SizedBox(
              width: 140,
              child: TextField(
                controller: _otpExpiryCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Expiry (mins)", border: OutlineInputBorder(), isDense: true),
              ),
            ),
            SizedBox(
              width: 130,
              child: TextField(
                controller: _otpAttemptsCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Max Attempts", border: OutlineInputBorder(), isDense: true),
              ),
            ),
            SizedBox(
              width: 280,
              child: TextField(
                controller: _otpSubjectCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Email OTP Subject", border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text("Fallback to Email if SMS/WhatsApp fails", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          value: _otpFallbackToEmail,
          onChanged: (v) => _markDirty(() => _otpFallbackToEmail = v),
        ),
      ],
    );
  }

  Widget _buildEmailCard() {
    return _buildSectionCard(
      title: "Email / SMTP Setup",
      subtitle: "Sends onboarding OTPs and customer tax invoices via SMTP.",
      icon: Icons.mark_email_read_outlined,
      switchValue: _emailEnabled,
      onSwitchChanged: (v) => _markDirty(() => _emailEnabled = v),
      children: [
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _smtpHostCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "SMTP Host (e.g. smtp.gmail.com)", border: OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _smtpPortCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Port", border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _smtpFromEmailCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "From Email", border: OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _smtpFromNameCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Sender Name", border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _smtpUserCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "SMTP Username", border: OutlineInputBorder(), isDense: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _secretField(
                controller: _smtpPassCtrl,
                label: "SMTP App Password",
                hasSaved: _config.hasSmtpPassword,
                masked: _config.smtpPasswordMasked,
                visible: _showSmtpPass,
                onToggleVisible: () => setState(() => _showSmtpPass = !_showSmtpPass),
              ),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text("Enable SSL / TLS", style: TextStyle(fontSize: 13)),
          value: _smtpUseSsl,
          onChanged: (v) => _markDirty(() => _smtpUseSsl = v),
        ),
        _testBar(
          controller: _testEmailCtrl,
          hint: "Test email recipient (e.g. owner@shop.com)",
          buttonLabel: "Test Email",
          channel: "Email",
        ),
      ],
    );
  }

  Widget _buildSmsCard() {
    return _buildSectionCard(
      title: "SMS Gateway Setup",
      subtitle: "MSG91, Twilio, Fast2SMS, or Generic REST endpoint for mobile OTPs.",
      icon: Icons.sms_outlined,
      switchValue: _smsEnabled,
      onSwitchChanged: (v) => _markDirty(() => _smsEnabled = v),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _smsProvider,
                decoration: const InputDecoration(labelText: "SMS Provider", border: OutlineInputBorder(), isDense: true),
                items: const [
                  DropdownMenuItem(value: "GenericHttp", child: Text("Generic HTTP / REST")),
                  DropdownMenuItem(value: "Msg91", child: Text("MSG91")),
                  DropdownMenuItem(value: "Twilio", child: Text("Twilio")),
                  DropdownMenuItem(value: "Fast2Sms", child: Text("Fast2SMS")),
                ],
                onChanged: (v) => _markDirty(() => _smsProvider = v ?? "GenericHttp"),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _smsSenderIdCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Sender ID (e.g. LISTPS)", border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _smsApiUrlCtrl,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(labelText: "SMS API Endpoint URL", border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _secretField(
                controller: _smsApiKeyCtrl,
                label: "API Key / Account SID",
                hasSaved: _config.hasSmsApiKey,
                masked: _config.smsApiKeyMasked,
                visible: _showSmsKey,
                onToggleVisible: () => setState(() => _showSmsKey = !_showSmsKey),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _secretField(
                controller: _smsAuthTokenCtrl,
                label: "Auth Token (if Twilio)",
                hasSaved: _config.hasSmsAuthToken,
                masked: _config.smsAuthTokenMasked,
                visible: _showSmsToken,
                onToggleVisible: () => setState(() => _showSmsToken = !_showSmsToken),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _smsTemplateIdCtrl,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(labelText: "DLT / Provider Template ID (optional)", border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 12),
        _testBar(
          controller: _testSmsCtrl,
          hint: "Test mobile number (+919876543210)",
          buttonLabel: "Test SMS",
          channel: "Sms",
        ),
      ],
    );
  }

  Widget _buildWhatsAppCard() {
    return _buildSectionCard(
      title: "WhatsApp Business API",
      subtitle: "Meta Cloud API or custom webhook for WhatsApp OTPs & digital receipts.",
      icon: Icons.chat_bubble_outline,
      switchValue: _whatsAppEnabled,
      onSwitchChanged: (v) => _markDirty(() => _whatsAppEnabled = v),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _whatsAppProvider,
                decoration: const InputDecoration(labelText: "WhatsApp Provider", border: OutlineInputBorder(), isDense: true),
                items: const [
                  DropdownMenuItem(value: "MetaCloud", child: Text("Meta Cloud API")),
                  DropdownMenuItem(value: "GenericHttp", child: Text("Generic HTTP")),
                  DropdownMenuItem(value: "Twilio", child: Text("Twilio WhatsApp")),
                ],
                onChanged: (v) => _markDirty(() => _whatsAppProvider = v ?? "MetaCloud"),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _waPhoneIdCtrl,
                onChanged: (_) => _markDirty(),
                decoration: const InputDecoration(labelText: "Phone Number ID", border: OutlineInputBorder(), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _waApiUrlCtrl,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(
            labelText: "WhatsApp API URL (e.g. https://graph.facebook.com/v19.0/.../messages)",
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        _secretField(
          controller: _waAccessTokenCtrl,
          label: "Permanent Access Token",
          hasSaved: _config.hasWhatsAppAccessToken,
          masked: _config.whatsAppAccessTokenMasked,
          visible: _showWaToken,
          onToggleVisible: () => setState(() => _showWaToken = !_showWaToken),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _waTemplateNameCtrl,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(labelText: "Approved OTP Template Name (optional)", border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 12),
        _testBar(
          controller: _testWaCtrl,
          hint: "Test WhatsApp number (+919876543210)",
          buttonLabel: "Test WhatsApp",
          channel: "WhatsApp",
        ),
      ],
    );
  }

  Widget _buildRazorpayCard() {
    const webhookUrl = "https://litepos.onrender.com/api/v1/saas-payments/webhook/razorpay";
    return _buildSectionCard(
      title: "SaaS Subscription Payment Gateway",
      subtitle: "Razorpay keys for tenant subscription checkout & idempotent webhooks.",
      icon: Icons.account_balance_outlined,
      switchValue: _razorpayEnabled,
      onSwitchChanged: (v) => _markDirty(() => _razorpayEnabled = v),
      children: [
        TextField(
          controller: _rzpKeyIdCtrl,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(labelText: "Razorpay Key ID (rzp_live_... / rzp_test_...)", border: OutlineInputBorder(), isDense: true),
        ),
        const SizedBox(height: 10),
        _secretField(
          controller: _rzpSecretCtrl,
          label: "Razorpay Key Secret",
          hasSaved: _config.hasRazorpayKeySecret,
          masked: _config.razorpayKeySecretMasked,
          visible: _showRzpSecret,
          onToggleVisible: () => setState(() => _showRzpSecret = !_showRzpSecret),
        ),
        const SizedBox(height: 10),
        _secretField(
          controller: _rzpWebhookCtrl,
          label: "Razorpay Webhook Secret",
          hasSaved: _config.hasRazorpayWebhookSecret,
          masked: _config.razorpayWebhookSecretMasked,
          visible: _showRzpWebhook,
          onToggleVisible: () => setState(() => _showRzpWebhook = !_showRzpWebhook),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.backgroundLight,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.outlineLight),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Webhook Endpoint URL", style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text(webhookUrl, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: "Copy Webhook URL",
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () {
                  Clipboard.setData(const ClipboardData(text: webhookUrl));
                  AppToast.showSuccess(context, "Webhook URL copied.");
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _secretField({
    required TextEditingController controller,
    required String label,
    required bool hasSaved,
    required String? masked,
    required bool visible,
    required VoidCallback onToggleVisible,
  }) {
    return TextField(
      controller: controller,
      obscureText: !visible,
      onChanged: (_) => _markDirty(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hasSaved ? "Saved (${masked ?? '••••'}) — enter to replace" : "Enter secret",
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: IconButton(
          icon: Icon(visible ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
          onPressed: onToggleVisible,
        ),
      ),
    );
  }

  Widget _testBar({
    required TextEditingController controller,
    required String hint,
    required String buttonLabel,
    required String channel,
  }) {
    final busy = _testingChannel == channel;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder(), isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: _testingChannel != null ? null : () => _sendTest(channel, controller.text),
          icon: busy
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.send_outlined, size: 16),
          label: Text(buttonLabel),
        ),
      ],
    );
  }
}
