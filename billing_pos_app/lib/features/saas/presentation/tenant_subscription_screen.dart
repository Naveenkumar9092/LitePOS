import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:go_router/go_router.dart";
import "../../../core/routing/route_names.dart";
import "../../../core/theme/app_colors.dart";
import "../../../shared/widgets/app_toast.dart";
import "../../saas/data/saas_repository.dart";
import "../../saas/models/saas_models.dart";

class TenantSubscriptionScreen extends ConsumerStatefulWidget {
  const TenantSubscriptionScreen({super.key});

  @override
  ConsumerState<TenantSubscriptionScreen> createState() => _TenantSubscriptionScreenState();
}

class _TenantSubscriptionScreenState extends ConsumerState<TenantSubscriptionScreen> {
  bool _loading = true;
  String? _error;

  TenantSubscriptionModel? _sub;
  List<SubscriptionPlanModel> _plans = const [];
  List<SubscriptionInvoiceModel> _invoices = const [];
  List<SaasPaymentTransactionModel> _payments = const [];
  List<SupportAccessGrantModel> _grants = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(saasRepositoryProvider);
      final results = await Future.wait([
        repo.getMySubscription(),
        repo.getPublicPlans(),
        repo.getMySubscriptionInvoices(),
        repo.getMyPaymentHistory(),
        repo.getSupportGrants(),
      ]);
      if (mounted) {
        setState(() {
          _sub = results[0] as TenantSubscriptionModel;
          _plans = results[1] as List<SubscriptionPlanModel>;
          _invoices = results[2] as List<SubscriptionInvoiceModel>;
          _payments = results[3] as List<SaasPaymentTransactionModel>;
          _grants = results[4] as List<SupportAccessGrantModel>;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll("Exception: ", "");
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: AppColors.error)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _load, child: const Text("Retry")),
                    ],
                  ),
                )
              : ListView(
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("Subscription & Billing", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                              SizedBox(height: 2),
                              Text("Manage your store plan, usage quotas, SaaS invoices, and support grants.",
                                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go(RouteNames.onboarding),
                          icon: const Icon(Icons.checklist_rounded),
                          label: const Text("Onboarding Checklist"),
                        ),
                        const SizedBox(width: 8),
                        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (_sub != null) _buildCurrentPlanCard(_sub!),
                    const SizedBox(height: 20),
                    const Text("Available Plans", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: _plans.where((p) => p.monthlyPrice > 0).map(_buildPlanCard).toList(),
                    ),
                    const SizedBox(height: 22),
                    const Text("Subscription Invoices", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    if (_invoices.isEmpty)
                      const Text("No SaaS subscription invoices yet.", style: TextStyle(color: AppColors.textSecondary))
                    else
                      ..._invoices.map((inv) => Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: AppColors.outlineLight)),
                            child: ListTile(
                              title: Text("${inv.invoiceNumber} — ${inv.planName}", style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text("Issued: ${inv.issuedAtUtc.toLocal()} • Valid Until: ${inv.billingPeriodEndUtc.toLocal()}", style: const TextStyle(fontSize: 12)),
                              trailing: Text("₹${inv.totalAmount.toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          )),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        const Expanded(child: Text("Audited Support Access", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                        OutlinedButton.icon(
                          onPressed: _showGrantSupportDialog,
                          icon: const Icon(Icons.verified_user_outlined),
                          label: const Text("Grant Temporary Support Access"),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ..._grants.map((g) => Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: AppColors.outlineLight)),
                          child: ListTile(
                            title: Text(g.reason, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text("Expires: ${g.expiresAtUtc.toLocal()} • Active: ${g.isActive}"),
                            trailing: g.isActive
                                ? TextButton(
                                    onPressed: () async {
                                      await ref.read(saasRepositoryProvider).revokeSupportAccess(g.id);
                                      _load();
                                    },
                                    child: const Text("Revoke"),
                                  )
                                : null,
                          ),
                        )),
                    if (_payments.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      const Text("SaaS Payment History", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      ..._payments.map((p) => ListTile(
                            title: Text("${p.planName} • ₹${p.amount.toStringAsFixed(2)}"),
                            subtitle: Text("${p.gatewayOrderId} • ${p.statusLabel}"),
                          )),
                    ],
                  ],
                ),
    );
  }

  Widget _buildCurrentPlanCard(TenantSubscriptionModel s) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.outlineLight)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(s.planName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                Chip(
                  label: Text(s.statusLabel),
                  backgroundColor: s.isExpiredOrSuspended ? AppColors.errorContainer : AppColors.successContainer,
                ),
                const Spacer(),
                Text(
                  s.isTrial ? "${s.remainingTrialDays} trial days left" : "${s.remainingPeriodDays} days remaining",
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _quotaTile("Cashier Accounts", s.currentCashierUsers, s.maxCashierUsers)),
                const SizedBox(width: 16),
                Expanded(child: _quotaTile("Menu Products", s.currentProducts, s.maxProducts)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _quotaTile(String title, int used, int max) {
    final pct = max <= 0 ? 0.0 : (used / max).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("$title: $used / $max", style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: AppColors.primaryContainer, color: AppColors.primary),
      ],
    );
  }

  Widget _buildPlanCard(SubscriptionPlanModel p) {
    return SizedBox(
      width: 280,
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.planName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 6),
              Text("₹${p.monthlyPrice.toStringAsFixed(0)} / mo • ₹${p.yearlyPrice.toStringAsFixed(0)} / yr",
                  style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text("Up to ${p.maxCashierUsers} Cashiers • ${p.maxProducts} Products", style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _initiateUpgradeCheckout(p),
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                  child: const Text("Upgrade Monthly"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _initiateUpgradeCheckout(SubscriptionPlanModel p) async {
    try {
      final session = await ref.read(saasRepositoryProvider).initiateSaasCheckout(planId: p.id, billingCycle: 2);
      if (mounted) {
        AppToast.showSuccess(context, "Checkout Order ${session["gatewayOrderId"]} created (₹${session["amount"]}).");
      }
      _load();
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString().replaceAll("Exception: ", ""));
    }
  }

  Future<void> _showGrantSupportDialog() async {
    final reasonCtrl = TextEditingController(text: "Assistance with store configuration");
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Grant Temporary Support Access"),
        content: TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: "Reason (Audited, 60 min)")),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(saasRepositoryProvider).grantSupportAccess(reason: reasonCtrl.text.trim());
              _load();
            },
            child: const Text("Grant Access"),
          ),
        ],
      ),
    );
  }
}
