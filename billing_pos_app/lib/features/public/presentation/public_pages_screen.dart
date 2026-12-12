import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:go_router/go_router.dart";
import "../../../core/routing/route_names.dart";
import "../../../core/theme/app_colors.dart";
import "../../../shared/widgets/app_toast.dart";
import "../../saas/data/saas_repository.dart";
import "../../saas/models/saas_models.dart";
import "public_website_shell.dart";

enum PublicSection { landing, features, pricing, about, contact }

class PublicWebsiteScreen extends ConsumerStatefulWidget {
  final PublicSection section;

  const PublicWebsiteScreen({super.key, required this.section});

  @override
  ConsumerState<PublicWebsiteScreen> createState() => _PublicWebsiteScreenState();
}

class _PublicWebsiteScreenState extends ConsumerState<PublicWebsiteScreen> {
  List<SubscriptionPlanModel> _plans = const [];
  bool _loadingPlans = false;
  bool _yearlyBilling = false;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController(text: "ListPos SaaS Demo Request");
  final _messageCtrl = TextEditingController();
  bool _submittingContact = false;

  @override
  void initState() {
    super.initState();
    if (widget.section == PublicSection.pricing || widget.section == PublicSection.landing) {
      _loadPlans();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    setState(() => _loadingPlans = true);
    try {
      final plans = await ref.read(saasRepositoryProvider).getPublicPlans();
      if (mounted) {
        setState(() {
          _plans = plans;
          _loadingPlans = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPlans = false);
    }
  }

  String _routeForSection(PublicSection s) => switch (s) {
        PublicSection.landing => RouteNames.landing,
        PublicSection.features => RouteNames.features,
        PublicSection.pricing => RouteNames.pricing,
        PublicSection.about => RouteNames.about,
        PublicSection.contact => RouteNames.contact,
      };

  @override
  Widget build(BuildContext context) {
    return PublicWebsiteShell(
      currentRoute: _routeForSection(widget.section),
      child: switch (widget.section) {
        PublicSection.landing => _buildLanding(context),
        PublicSection.features => _buildFeatures(context),
        PublicSection.pricing => _buildPricing(context),
        PublicSection.about => _buildAbout(context),
        PublicSection.contact => _buildContact(context),
      },
    );
  }

  Widget _buildLanding(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 56),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFEBF4F6), Color(0xFFFFFFFF)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    "Multi-Tenant Cloud POS • 14-Day Free Trial",
                    style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  "Fast, Reliable Cloud POS Built for Cafes, Food Courts & Ice Cream Counters",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: AppColors.textPrimary, height: 1.2),
                ),
                const SizedBox(height: 16),
                const Text(
                  "Bill customers in seconds, print crisp 58mm & 80mm thermal receipts, stay GST-compliant, and keep billing even offline with automatic sync.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: AppColors.textSecondary, height: 1.5),
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => context.go(RouteNames.register),
                      icon: const Icon(Icons.rocket_launch_outlined),
                      label: const Text("Start 14-Day Free Trial"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go(RouteNames.pricing),
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text("View Subscription Plans"),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        _buildFeaturesGrid(),
        if (_plans.isNotEmpty) _buildPricingSection(),
      ],
    );
  }

  Widget _buildFeatures(BuildContext context) {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            children: [
              Text("Everything Your Store Needs", style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              SizedBox(height: 8),
              Text("Built around speed, GST compliance, thermal printing, and strict store isolation.",
                  style: TextStyle(color: AppColors.textSecondary)),
            ],
          ),
        ),
        _buildFeaturesGrid(),
      ],
    );
  }

  Widget _buildFeaturesGrid() {
    const items = [
      (Icons.bolt_rounded, "Express POS Billing", "Touch-friendly cart, held bills, Cash/UPI/Card/Split tenders & instant GST calculation."),
      (Icons.print_rounded, "58mm & 80mm Thermal Printing", "Bluetooth, USB & LAN ESC/POS support with Admin-customizable receipt layouts."),
      (Icons.cloud_off_rounded, "Offline-First Counter Mode", "Keep billing if internet drops; queue encrypted offline bills & auto-reconcile on reconnect."),
      (Icons.receipt_long_rounded, "GST & HSN Ready", "Configurable CGST/SGST/IGST rates, credit notes, and instant GST summary reports."),
      (Icons.lock_outline_rounded, "Complete Tenant Isolation", "Every shop owns its private catalog, cashiers, invoices, customers, and printer profiles."),
      (Icons.analytics_outlined, "Live Revenue & Cashier Reports", "Daily sales, product performance, cash drawer reconciliation, and CSV exports."),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: Wrap(
          spacing: 18,
          runSpacing: 18,
          children: items
              .map((item) => SizedBox(
                    width: 330,
                    child: Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: AppColors.outlineLight),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(item.$1, color: AppColors.primaryDark),
                            ),
                            const SizedBox(height: 14),
                            Text(item.$2, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            Text(item.$3, style: const TextStyle(color: AppColors.textSecondary, height: 1.45, fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _buildPricing(BuildContext context) => _buildPricingSection();

  Widget _buildPricingSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: Column(
          children: [
            const Text("Simple, Transparent SaaS Pricing", style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text("Monthly"),
                Switch(value: _yearlyBilling, onChanged: (v) => setState(() => _yearlyBilling = v), activeTrackColor: AppColors.primary),
                const Text("Yearly (Save up to 2 months)"),
              ],
            ),
            const SizedBox(height: 20),
            if (_loadingPlans)
              const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())
            else if (_plans.isEmpty)
              const Text("Plans are loading from server or unavailable offline. Start a 14-day free trial anytime!")
            else
              Wrap(
                spacing: 18,
                runSpacing: 18,
                alignment: WrapAlignment.center,
                children: _plans.map((p) {
                  final price = _yearlyBilling ? p.yearlyPrice : p.monthlyPrice;
                  final cycleLabel = p.planType == 1 ? "${p.trialDurationDays} Days Free" : (_yearlyBilling ? "/ year" : "/ month");
                  return SizedBox(
                    width: 310,
                    child: Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: p.planType == 3 ? AppColors.primary : AppColors.outlineLight, width: p.planType == 3 ? 2 : 1),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.planName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                            if (p.description != null) ...[
                              const SizedBox(height: 6),
                              Text(p.description!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            ],
                            const SizedBox(height: 16),
                            Text(
                              price == 0 ? "₹0" : "₹${price.toStringAsFixed(0)}",
                              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                            ),
                            Text(cycleLabel, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            const Divider(height: 24),
                            _planBullet("Up to ${p.maxCashierUsers} Cashier users"),
                            _planBullet("Up to ${p.maxProducts} Menu products"),
                            if (p.enableGst) _planBullet("GST & HSN tax engine"),
                            if (p.enablePrinterCustomization) _planBullet("58mm & 80mm Receipt Designer"),
                            if (p.enableOfflinePos) _planBullet("Offline POS billing & auto-sync"),
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: () => context.go("${RouteNames.register}?planId=${p.id}"),
                                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                                child: Text(price == 0 ? "Start Free Trial" : "Choose ${p.planName}"),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _planBullet(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            const Icon(Icons.check_circle_outline, size: 16, color: AppColors.success),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
          ],
        ),
      );

  Widget _buildAbout(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("About ListPos", style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            SizedBox(height: 14),
            Text(
              "ListPos is built specifically for high-velocity hospitality counters — Cafes, Food Courts, and Ice Cream & Dessert parlors. We focus on sub-second billing UX, rock-solid thermal printing on both 58mm Bluetooth and 80mm LAN printers, and secure single-store multi-tenant cloud architecture.",
              style: TextStyle(fontSize: 15, height: 1.65, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContact(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.outlineLight)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Contact Sales & Support", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: "Your Name", border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: "Email Address", border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: "Phone Number (Optional)", border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _subjectCtrl, decoration: const InputDecoration(labelText: "Subject", border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _messageCtrl, maxLines: 4, decoration: const InputDecoration(labelText: "Message", border: OutlineInputBorder())),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _submittingContact ? null : _submitContact,
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: Text(_submittingContact ? "Sending..." : "Send Inquiry"),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submitContact() async {
    setState(() => _submittingContact = true);
    try {
      await ref.read(saasRepositoryProvider).submitContactInquiry(
            name: _nameCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
            phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
            subject: _subjectCtrl.text.trim(),
            message: _messageCtrl.text.trim(),
          );
      if (mounted) {
        _messageCtrl.clear();
        AppToast.showSuccess(context, "Inquiry sent! Our team will contact you shortly.");
      }
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString().replaceAll("Exception: ", ""));
    } finally {
      if (mounted) setState(() => _submittingContact = false);
    }
  }
}
