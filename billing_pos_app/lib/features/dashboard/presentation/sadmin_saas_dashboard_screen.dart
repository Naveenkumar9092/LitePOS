import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "../../../core/theme/app_colors.dart";
import "../../../shared/widgets/app_toast.dart";
import "../../saas/data/saas_repository.dart";
import "../../saas/models/saas_models.dart";
import "widgets/sadmin_communication_setup_panel.dart";

class SAdminSaasDashboardScreen extends ConsumerStatefulWidget {
  const SAdminSaasDashboardScreen({super.key});

  @override
  ConsumerState<SAdminSaasDashboardScreen> createState() => _SAdminSaasDashboardScreenState();
}

class _SAdminSaasDashboardScreenState extends ConsumerState<SAdminSaasDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _loading = true;
  String? _error;

  SAdminSaasOverviewModel? _overview;
  List<TenantSubscriptionModel> _tenants = const [];
  List<SubscriptionPlanModel> _plans = const [];
  List<SaasPaymentTransactionModel> _transactions = const [];
  List<SupportAccessGrantModel> _grants = const [];

  final _searchCtrl = TextEditingController();
  int? _statusFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(saasRepositoryProvider);
      final results = await Future.wait([
        repo.getSAdminSaasOverview(),
        repo.getAdminTenantSubscriptions(status: _statusFilter, search: _searchCtrl.text.trim()),
        repo.getPublicPlans(),
        repo.getAdminTransactions(),
        repo.getSupportGrants(),
      ]);
      if (mounted) {
        setState(() {
          _overview = results[0] as SAdminSaasOverviewModel;
          _tenants = results[1] as List<TenantSubscriptionModel>;
          _plans = results[2] as List<SubscriptionPlanModel>;
          _transactions = results[3] as List<SaasPaymentTransactionModel>;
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
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Platform SaaS Command Center", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text(
                      "Manage tenants, configurable plans, SaaS subscription revenue (MRR/ARR), and audited support grants.",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loadAll,
                icon: const Icon(Icons.refresh),
                label: const Text("Refresh"),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _showCreatePlanDialog,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                icon: const Icon(Icons.add),
                label: const Text("New Plan"),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_overview != null) _buildKpiRow(_overview!),
          const SizedBox(height: 16),
          TabBar(
            controller: _tabController,
            labelColor: AppColors.primaryDark,
            indicatorColor: AppColors.primary,
            tabs: const [
              Tab(text: "Tenants & Trials"),
              Tab(text: "Plans"),
              Tab(text: "SaaS Revenue"),
              Tab(text: "Audited Support"),
              Tab(text: "OTP & Messaging Setup"),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.error)))
                        : _buildTenantsTab(),
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.error)))
                        : _buildPlansTab(),
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.error)))
                        : _buildPaymentsTab(),
                _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.error)))
                        : _buildSupportTab(),
                const SAdminCommunicationSetupPanel(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(SAdminSaasOverviewModel o) {
    final cards = [
      ("Total Tenants", "${o.totalTenants}", Icons.store_mall_directory_outlined, AppColors.primaryDark),
      ("Active Paid", "${o.activeTenants}", Icons.verified_outlined, AppColors.success),
      ("Free Trials", "${o.trialTenants}", Icons.hourglass_top_outlined, AppColors.info),
      ("Expired / Susp.", "${o.expiredSubscriptions} / ${o.suspendedTenants}", Icons.block_outlined, AppColors.warning),
      ("MRR", "₹${o.monthlyRecurringRevenue.toStringAsFixed(0)}", Icons.trending_up_rounded, AppColors.primaryDark),
      ("ARR", "₹${o.annualRecurringRevenue.toStringAsFixed(0)}", Icons.auto_graph_rounded, AppColors.success),
      ("SaaS Revenue", "₹${o.totalSubscriptionRevenue.toStringAsFixed(0)}", Icons.account_balance_wallet_outlined, AppColors.primaryDark),
      ("Renewals (7d)", "${o.upcomingRenewalsCount}", Icons.event_repeat_outlined, AppColors.warning),
    ];

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: cards
          .map((c) => SizedBox(
                width: 195,
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(c.$3, size: 18, color: c.$4),
                            const SizedBox(width: 6),
                            Expanded(child: Text(c.$1, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(c.$2, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.$4)),
                      ],
                    ),
                  ),
                ),
              ))
          .toList(),
    );
  }

  Widget _buildTenantsTab() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  hintText: "Search tenant name, code, or email...",
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _loadAll(),
              ),
            ),
            const SizedBox(width: 12),
            DropdownButton<int?>(
              value: _statusFilter,
              hint: const Text("All Statuses"),
              items: const [
                DropdownMenuItem(value: null, child: Text("All Statuses")),
                DropdownMenuItem(value: 1, child: Text("Active")),
                DropdownMenuItem(value: 2, child: Text("Trial Active")),
                DropdownMenuItem(value: 4, child: Text("Renewal Due")),
                DropdownMenuItem(value: 5, child: Text("Expired")),
                DropdownMenuItem(value: 6, child: Text("Suspended")),
              ],
              onChanged: (v) {
                setState(() => _statusFilter = v);
                _loadAll();
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _tenants.isEmpty
              ? const Center(child: Text("No tenant subscriptions match the current filter."))
              : ListView.builder(
                  itemCount: _tenants.length,
                  itemBuilder: (context, idx) {
                    final t = _tenants[idx];
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
                      child: ListTile(
                        title: Text("${t.companyName} (${t.tenantCode ?? 'TENANT'})", style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          "Plan: ${t.planName} • Status: ${t.statusLabel} • Cashiers ${t.currentCashierUsers}/${t.maxCashierUsers} • Products ${t.currentProducts}/${t.maxProducts}",
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Wrap(
                          spacing: 6,
                          children: [
                            OutlinedButton(
                              onPressed: () => _extendTrial(t),
                              child: const Text("+7d Trial"),
                            ),
                            OutlinedButton(
                              onPressed: () => _showAssignPlanDialog(t),
                              child: const Text("Change Plan"),
                            ),
                            ElevatedButton(
                              onPressed: () => _toggleTenantStatus(t),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: t.status == 6 ? AppColors.success : AppColors.error,
                                foregroundColor: Colors.white,
                              ),
                              child: Text(t.status == 6 ? "Activate" : "Suspend"),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPlansTab() {
    return ListView.builder(
      itemCount: _plans.length,
      itemBuilder: (context, idx) {
        final p = _plans[idx];
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
          child: ListTile(
            title: Text("${p.planName} (${p.planCode})", style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
              "Monthly ₹${p.monthlyPrice.toStringAsFixed(0)} • Yearly ₹${p.yearlyPrice.toStringAsFixed(0)} • Max Cashiers: ${p.maxCashierUsers} • Max Products: ${p.maxProducts} • Trial: ${p.trialDurationDays}d",
              style: const TextStyle(fontSize: 12),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentsTab() {
    return _transactions.isEmpty
        ? const Center(child: Text("No SaaS subscription payment transactions recorded yet."))
        : ListView.builder(
            itemCount: _transactions.length,
            itemBuilder: (context, idx) {
              final txn = _transactions[idx];
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
                child: ListTile(
                  title: Text("${txn.companyName} — ${txn.planName} (₹${txn.amount.toStringAsFixed(2)})",
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text("Order: ${txn.gatewayOrderId} • Status: ${txn.statusLabel}", style: const TextStyle(fontSize: 12)),
                  trailing: txn.status == 2
                      ? OutlinedButton(
                          onPressed: () => _refundTxn(txn),
                          child: const Text("Refund"),
                        )
                      : null,
                ),
              );
            },
          );
  }

  Widget _buildSupportTab() {
    return _grants.isEmpty
        ? const Center(child: Text("No support access grants requested by tenants yet."))
        : ListView.builder(
            itemCount: _grants.length,
            itemBuilder: (context, idx) {
              final g = _grants[idx];
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
                child: ListTile(
                  title: Text("${g.companyName} • ${g.isActive ? 'Active Grant' : 'Expired / Revoked'}",
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text("Reason: ${g.reason} • Expires: ${g.expiresAtUtc.toLocal()}", style: const TextStyle(fontSize: 12)),
                  trailing: g.isActive
                      ? TextButton(
                          onPressed: () async {
                            await ref.read(saasRepositoryProvider).revokeSupportAccess(g.id);
                            _loadAll();
                          },
                          child: const Text("Revoke"),
                        )
                      : null,
                ),
              );
            },
          );
  }

  Future<void> _extendTrial(TenantSubscriptionModel t) async {
    try {
      await ref.read(saasRepositoryProvider).extendTenantTrial(t.companyId, 7, "Extended by SAdmin");
      if (mounted) AppToast.showSuccess(context, "Trial extended by 7 days.");
      _loadAll();
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString());
    }
  }

  Future<void> _toggleTenantStatus(TenantSubscriptionModel t) async {
    final targetStatus = t.status == 6 ? 1 : 6;
    try {
      await ref.read(saasRepositoryProvider).updateTenantSubscriptionStatus(
            t.companyId,
            targetStatus,
            targetStatus == 6 ? "Suspended by SAdmin" : "Reactivated by SAdmin",
          );
      if (mounted) AppToast.showSuccess(context, targetStatus == 6 ? "Tenant suspended." : "Tenant activated.");
      _loadAll();
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString());
    }
  }

  Future<void> _refundTxn(SaasPaymentTransactionModel txn) async {
    try {
      await ref.read(saasRepositoryProvider).refundAdminTransaction(txn.id, reason: "SAdmin initiated SaaS refund");
      if (mounted) AppToast.showSuccess(context, "SaaS transaction refunded.");
      _loadAll();
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString());
    }
  }

  Future<void> _showAssignPlanDialog(TenantSubscriptionModel t) async {
    if (_plans.isEmpty) return;
    int selectedPlan = _plans.first.id;
    int cycle = 2;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text("Change Plan: ${t.companyName}"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: selectedPlan,
                decoration: const InputDecoration(labelText: "Plan"),
                items: _plans.map((p) => DropdownMenuItem(value: p.id, child: Text(p.planName))).toList(),
                onChanged: (v) => setS(() => selectedPlan = v ?? selectedPlan),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: cycle,
                decoration: const InputDecoration(labelText: "Billing Cycle"),
                items: const [
                  DropdownMenuItem(value: 2, child: Text("Monthly")),
                  DropdownMenuItem(value: 3, child: Text("Yearly")),
                ],
                onChanged: (v) => setS(() => cycle = v ?? 2),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await ref.read(saasRepositoryProvider).assignTenantPlan(t.companyId, selectedPlan, cycle);
                _loadAll();
              },
              child: const Text("Apply Plan"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCreatePlanDialog() async {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final monthlyCtrl = TextEditingController(text: "1499");
    final yearlyCtrl = TextEditingController(text: "14990");
    final cashiersCtrl = TextEditingController(text: "10");
    final productsCtrl = TextEditingController(text: "1000");

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Create Subscription Plan"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: "Plan Code (e.g. GROWTH_MO)")),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: "Plan Name")),
              TextField(controller: monthlyCtrl, decoration: const InputDecoration(labelText: "Monthly Price (INR)")),
              TextField(controller: yearlyCtrl, decoration: const InputDecoration(labelText: "Yearly Price (INR)")),
              TextField(controller: cashiersCtrl, decoration: const InputDecoration(labelText: "Max Cashiers")),
              TextField(controller: productsCtrl, decoration: const InputDecoration(labelText: "Max Products")),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(saasRepositoryProvider).createPlan({
                "planCode": codeCtrl.text.trim(),
                "planName": nameCtrl.text.trim(),
                "planType": 2,
                "monthlyPrice": double.tryParse(monthlyCtrl.text) ?? 999,
                "yearlyPrice": double.tryParse(yearlyCtrl.text) ?? 9990,
                "trialDurationDays": 14,
                "maxCashierUsers": int.tryParse(cashiersCtrl.text) ?? 5,
                "maxProducts": int.tryParse(productsCtrl.text) ?? 500,
              });
              _loadAll();
            },
            child: const Text("Create"),
          ),
        ],
      ),
    );
  }
}
