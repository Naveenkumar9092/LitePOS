import "package:billing_pos_app/features/dashboard/presentation/widgets/sadmin_communication_setup_panel.dart";
import "package:billing_pos_app/features/saas/data/saas_repository.dart";
import "package:billing_pos_app/features/saas/models/saas_models.dart";
import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:flutter_test/flutter_test.dart";

class _FakeCommSaasRepository implements SaasRepository {
  PlatformCommunicationConfigModel current = PlatformCommunicationConfigModel.fromJson({
    "emailEnabled": true,
    "smtpHost": "smtp.gmail.com",
    "smtpPort": 587,
    "smtpUseSsl": true,
    "smtpUsername": "noreply@listpos.in",
    "hasSmtpPassword": true,
    "smtpPasswordMasked": "••••1234",
    "smtpFromEmail": "noreply@listpos.in",
    "smtpFromName": "ListPos",
    "smsEnabled": false,
    "smsProvider": "Msg91",
    "hasSmsApiKey": false,
    "hasSmsAuthToken": false,
    "whatsAppEnabled": true,
    "whatsAppProvider": "MetaCloud",
    "hasWhatsAppAccessToken": true,
    "whatsAppAccessTokenMasked": "••••xy99",
    "otpPrimaryChannel": "Email",
    "otpFallbackToEmail": true,
    "otpLength": 6,
    "otpExpiryMinutes": 10,
    "otpMaxAttempts": 5,
    "otpSubjectTemplate": "Your ListPos Verification Code",
    "razorpayEnabled": false,
    "hasRazorpayKeySecret": false,
    "hasRazorpayWebhookSecret": false,
  });

  Map<String, dynamic>? lastSavedPayload;
  String? lastTestChannel;
  String? lastTestRecipient;

  @override
  Future<PlatformCommunicationConfigModel> getCommunicationConfig() async => current;

  @override
  Future<PlatformCommunicationConfigModel> updateCommunicationConfig(Map<String, dynamic> payload) async {
    lastSavedPayload = payload;
    current = PlatformCommunicationConfigModel.fromJson({
      "emailEnabled": payload["emailEnabled"] ?? false,
      "smtpHost": payload["smtpHost"],
      "smtpPort": payload["smtpPort"] ?? 587,
      "smtpUseSsl": payload["smtpUseSsl"] ?? true,
      "smtpUsername": payload["smtpUsername"],
      "hasSmtpPassword": current.hasSmtpPassword || payload["smtpPassword"] != null,
      "smtpPasswordMasked": current.smtpPasswordMasked,
      "smtpFromEmail": payload["smtpFromEmail"],
      "smtpFromName": payload["smtpFromName"],
      "smsEnabled": payload["smsEnabled"] ?? false,
      "smsProvider": payload["smsProvider"] ?? "Msg91",
      "smsApiUrl": payload["smsApiUrl"],
      "hasSmsApiKey": payload["smsApiKey"] != null,
      "hasSmsAuthToken": payload["smsAuthToken"] != null,
      "smsSenderId": payload["smsSenderId"],
      "smsTemplateId": payload["smsTemplateId"],
      "whatsAppEnabled": payload["whatsAppEnabled"] ?? false,
      "whatsAppProvider": payload["whatsAppProvider"] ?? "MetaCloud",
      "whatsAppApiUrl": payload["whatsAppApiUrl"],
      "hasWhatsAppAccessToken": current.hasWhatsAppAccessToken || payload["whatsAppAccessToken"] != null,
      "whatsAppPhoneNumberId": payload["whatsAppPhoneNumberId"],
      "whatsAppOtpTemplateName": payload["whatsAppOtpTemplateName"],
      "otpPrimaryChannel": payload["otpPrimaryChannel"] ?? "Email",
      "otpFallbackToEmail": payload["otpFallbackToEmail"] ?? true,
      "otpLength": payload["otpLength"] ?? 6,
      "otpExpiryMinutes": payload["otpExpiryMinutes"] ?? 10,
      "otpMaxAttempts": payload["otpMaxAttempts"] ?? 5,
      "otpSubjectTemplate": payload["otpSubjectTemplate"] ?? "Your ListPos Verification Code",
      "razorpayEnabled": payload["razorpayEnabled"] ?? false,
      "razorpayKeyId": payload["razorpayKeyId"],
      "hasRazorpayKeySecret": payload["razorpayKeySecret"] != null,
      "hasRazorpayWebhookSecret": payload["razorpayWebhookSecret"] != null,
    });
    return current;
  }

  @override
  Future<String> testCommunicationChannel({
    required String channel,
    required String recipient,
    String? message,
  }) async {
    lastTestChannel = channel;
    lastTestRecipient = recipient;
    return "Test $channel dispatched to $recipient.";
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets("SAdmin Communication Setup Panel loads masked config, saves SMS/Email/WhatsApp/OTP, and triggers tests", (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final fakeRepo = _FakeCommSaasRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [saasRepositoryProvider.overrideWithValue(fakeRepo)],
        child: const MaterialApp(
          home: Scaffold(body: SAdminCommunicationSetupPanel()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("OTP Policy & Channel Routing"), findsOneWidget);
    expect(find.text("Email / SMTP Setup"), findsOneWidget);
    expect(find.text("SMS Gateway Setup"), findsOneWidget);
    expect(find.text("WhatsApp Business API"), findsOneWidget);
    expect(find.text("SaaS Subscription Payment Gateway"), findsOneWidget);
    expect(find.text("Email OTP: ON"), findsOneWidget);
    expect(find.text("SMS: OFF"), findsOneWidget);
    expect(find.text("WhatsApp: ON"), findsOneWidget);

    // Edit SMTP host and save -> omitted password stays null so server preserves secret
    await tester.enterText(find.widgetWithText(TextField, "SMTP Host (e.g. smtp.gmail.com)"), "smtp.sendgrid.net");
    await tester.tap(find.byKey(const Key("save_platform_setup_btn")));
    await tester.pumpAndSettle();

    expect(fakeRepo.lastSavedPayload, isNotNull);
    expect(fakeRepo.lastSavedPayload!["smtpHost"], "smtp.sendgrid.net");
    expect(fakeRepo.lastSavedPayload!["smtpPassword"], isNull);

    // Trigger Test Email
    await tester.enterText(find.widgetWithText(TextField, "Test email recipient (e.g. owner@shop.com)"), "check@store.in");
    await tester.ensureVisible(find.text("Test Email"));
    await tester.tap(find.text("Test Email"));
    await tester.pumpAndSettle();

    expect(fakeRepo.lastTestChannel, "Email");
    expect(fakeRepo.lastTestRecipient, "check@store.in");

    // Allow AppToast auto-dismiss timer (2.4s) to complete cleanly before teardown
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
