import "dart:convert";
import "package:billing_pos_app/core/storage/storage_service.dart";
import "../models/saas_models.dart";

/// Caches per-tenant subscription entitlement snapshots locally and prevents
/// indefinite offline POS billing when a subscription or offline grace window expires.
class OfflineSubscriptionGuard {
  static const Duration maxOfflineUnverifiedGrace = Duration(hours: 72);

  final IStorageService? _storage;

  OfflineSubscriptionGuard([this._storage]);

  static String snapshotKey(int companyId) => "tenant_${companyId}_subscription_snapshot";

  Future<void> cacheSubscription(TenantSubscriptionModel subscription) async {
    if (_storage == null || subscription.companyId <= 0) return;
    final payload = {
      "companyId": subscription.companyId,
      "status": subscription.status,
      "graceEndsAtUtc": subscription.graceEndsAtUtc?.toUtc().toIso8601String(),
      "currentPeriodEndUtc": subscription.currentPeriodEndUtc.toUtc().toIso8601String(),
      "enableOfflinePos": subscription.enableOfflinePos,
      "enableBilling": subscription.enableBilling,
      "verifiedAtUtc": DateTime.now().toUtc().toIso8601String(),
    };
    await _storage.write(snapshotKey(subscription.companyId), jsonEncode(payload));
  }

  Future<({bool allowed, String? reason})> checkOfflineBillingAllowed(
    int companyId, {
    DateTime? nowUtc,
  }) async {
    if (_storage == null || companyId <= 0) {
      return (allowed: true, reason: null);
    }

    final raw = await _storage.read(snapshotKey(companyId));
    if (raw == null || raw.isEmpty) {
      // No subscription snapshot cached yet; allow cleanly unless snapshot exists and is expired.
      return (allowed: true, reason: null);
    }

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final status = (map["status"] as num?)?.toInt() ?? 1;
      final enableOffline = map["enableOfflinePos"] as bool? ?? true;
      final enableBilling = map["enableBilling"] as bool? ?? true;

      if (!enableBilling || !enableOffline) {
        return (
          allowed: false,
          reason: "Offline POS or billing is disabled in your current subscription plan."
        );
      }

      if (status == 6 || status == 7) {
        return (
          allowed: false,
          reason: "Your subscription is suspended or cancelled. Connect online and contact support or renew."
        );
      }

      final now = (nowUtc ?? DateTime.now()).toUtc();
      final graceEndsAt = DateTime.tryParse(map["graceEndsAtUtc"]?.toString() ?? "");
      if (status == 5 && (graceEndsAt == null || graceEndsAt.isBefore(now))) {
        return (
          allowed: false,
          reason: "Your subscription and offline grace period have expired. Please connect online to renew."
        );
      }

      final verifiedAt = DateTime.tryParse(map["verifiedAtUtc"]?.toString() ?? "");
      if (verifiedAt != null && now.difference(verifiedAt) > maxOfflineUnverifiedGrace) {
        return (
          allowed: false,
          reason: "Offline grace limit (72 hours without online verification) reached. Connect to internet to sync subscription."
        );
      }

      return (allowed: true, reason: null);
    } catch (_) {
      return (allowed: true, reason: null);
    }
  }
}
