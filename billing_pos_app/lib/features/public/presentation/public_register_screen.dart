import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:go_router/go_router.dart";
import "../../../core/routing/route_names.dart";
import "../../../core/theme/app_colors.dart";
import "../../../shared/widgets/app_toast.dart";
import "../../authentication/presentation/auth_state.dart";
import "../../saas/data/saas_repository.dart";
import "../../saas/models/saas_models.dart";
import "public_website_shell.dart";

class PublicRegisterScreen extends ConsumerStatefulWidget {
  final int? initialPlanId;

  const PublicRegisterScreen({super.key, this.initialPlanId});

  @override
  ConsumerState<PublicRegisterScreen> createState() => _PublicRegisterScreenState();
}

class _PublicRegisterScreenState extends ConsumerState<PublicRegisterScreen> {
  int _step = 0;
  bool _sendingOtp = false;
  bool _submitting = false;
  String? _sandboxOtpHint;

  final _ownerNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  final _shopNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController(text: "Tamil Nadu");
  final _pincodeCtrl = TextEditingController();
  final _gstinCtrl = TextEditingController();
  int _businessType = 1; // 1=Cafe, 2=FoodCourt, 3=IceCreamAndDesserts

  List<SubscriptionPlanModel> _plans = const [];
  int? _selectedPlanId;

  @override
  void initState() {
    super.initState();
    _selectedPlanId = widget.initialPlanId;
    _loadPlans();
  }

  @override
  void dispose() {
    _ownerNameCtrl.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _otpCtrl.dispose();
    _shopNameCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();
    _gstinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    try {
      final plans = await ref.read(saasRepositoryProvider).getPublicPlans();
      if (mounted) {
        setState(() {
          _plans = plans;
          _selectedPlanId ??= plans.isNotEmpty ? plans.first.id : null;
        });
      }
    } catch (_) {}
  }

  Future<void> _sendOtp() async {
    setState(() => _sendingOtp = true);
    try {
      final res = await ref.read(saasRepositoryProvider).sendRegistrationOtp(
            email: _emailCtrl.text.trim(),
            mobileNumber: _mobileCtrl.text.trim(),
          );
      if (mounted) {
        setState(() {
          _sandboxOtpHint = res["sandboxOtpPreview"]?.toString();
          if (_sandboxOtpHint != null && _otpCtrl.text.isEmpty) {
            _otpCtrl.text = _sandboxOtpHint!;
          }
        });
        AppToast.showSuccess(context, res["message"]?.toString() ?? "OTP sent.");
      }
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString().replaceAll("Exception: ", ""));
    } finally {
      if (mounted) setState(() => _sendingOtp = false);
    }
  }

  Future<void> _completeRegistration() async {
    setState(() => _submitting = true);
    try {
      final result = await ref.read(saasRepositoryProvider).registerTenant({
        "ownerName": _ownerNameCtrl.text.trim(),
        "email": _emailCtrl.text.trim(),
        "mobileNumber": _mobileCtrl.text.trim(),
        "username": _usernameCtrl.text.trim(),
        "password": _passwordCtrl.text,
        "confirmPassword": _confirmPasswordCtrl.text,
        "shopName": _shopNameCtrl.text.trim(),
        "businessType": _businessType,
        "addressLine1": _addressCtrl.text.trim(),
        "city": _cityCtrl.text.trim(),
        "state": _stateCtrl.text.trim(),
        "pincode": _pincodeCtrl.text.trim(),
        "country": "India",
        "gstin": _gstinCtrl.text.trim().isEmpty ? null : _gstinCtrl.text.trim(),
        "planId": _selectedPlanId,
        "billingCycle": 1,
        "verificationCode": _otpCtrl.text.trim(),
      });

      await ref.read(authRepositoryProvider).persistAuthenticatedSession(result.authSession);
      await ref.read(authNotifierProvider.notifier).checkInitialAuth();

      if (mounted) {
        AppToast.showSuccess(context, "Welcome to ListPos! Your 14-day free trial is active.");
        context.go(RouteNames.onboarding);
      }
    } catch (e) {
      if (mounted) AppToast.showError(context, e.toString().replaceAll("Exception: ", ""));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PublicWebsiteShell(
      currentRoute: RouteNames.register,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppColors.outlineLight)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Start Your ListPos Store", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  const Text("Register your single-store tenant account and activate your free trial in 3 steps.",
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  const SizedBox(height: 20),
                  Stepper(
                    currentStep: _step,
                    physics: const ClampingScrollPhysics(),
                    onStepContinue: () {
                      if (_step < 2) {
                        setState(() => _step++);
                      } else if (!_submitting) {
                        _completeRegistration();
                      }
                    },
                    onStepCancel: _step > 0 ? () => setState(() => _step--) : null,
                    controlsBuilder: (context, details) => Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Row(
                        children: [
                          ElevatedButton(
                            onPressed: _submitting ? null : details.onStepContinue,
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                            child: Text(_step < 2 ? "Continue" : (_submitting ? "Creating Store..." : "Create Store & Start Trial")),
                          ),
                          if (_step > 0) ...[
                            const SizedBox(width: 12),
                            TextButton(onPressed: details.onStepCancel, child: const Text("Back")),
                          ],
                        ],
                      ),
                    ),
                    steps: [
                      Step(
                        title: const Text("Owner Details & Email Verification"),
                        isActive: _step >= 0,
                        content: Column(
                          children: [
                            TextField(controller: _ownerNameCtrl, decoration: const InputDecoration(labelText: "Owner Full Name *")),
                            const SizedBox(height: 10),
                            TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: "Business Email *")),
                            const SizedBox(height: 10),
                            TextField(controller: _mobileCtrl, decoration: const InputDecoration(labelText: "Mobile Number *")),
                            const SizedBox(height: 10),
                            TextField(controller: _usernameCtrl, decoration: const InputDecoration(labelText: "Admin Login Username *")),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: _passwordCtrl, obscureText: true, decoration: const InputDecoration(labelText: "Password *"))),
                                const SizedBox(width: 12),
                                Expanded(child: TextField(controller: _confirmPasswordCtrl, obscureText: true, decoration: const InputDecoration(labelText: "Confirm Password *"))),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: _otpCtrl, decoration: const InputDecoration(labelText: "6-Digit Verification OTP *"))),
                                const SizedBox(width: 10),
                                OutlinedButton(
                                  onPressed: _sendingOtp ? null : _sendOtp,
                                  child: Text(_sendingOtp ? "Sending..." : "Send OTP"),
                                ),
                              ],
                            ),
                            if (_sandboxOtpHint != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text("Sandbox OTP: $_sandboxOtpHint", style: const TextStyle(fontSize: 12, color: AppColors.success)),
                              ),
                          ],
                        ),
                      ),
                      Step(
                        title: const Text("Shop / Company Information"),
                        isActive: _step >= 1,
                        content: Column(
                          children: [
                            TextField(controller: _shopNameCtrl, decoration: const InputDecoration(labelText: "Shop / Brand Name *")),
                            const SizedBox(height: 10),
                            DropdownButtonFormField<int>(
                              initialValue: _businessType,
                              decoration: const InputDecoration(labelText: "Business Category"),
                              items: const [
                                DropdownMenuItem(value: 1, child: Text("Cafe")),
                                DropdownMenuItem(value: 2, child: Text("Food Court")),
                                DropdownMenuItem(value: 3, child: Text("Ice Cream & Desserts")),
                              ],
                              onChanged: (v) => setState(() => _businessType = v ?? 1),
                            ),
                            const SizedBox(height: 10),
                            TextField(controller: _addressCtrl, decoration: const InputDecoration(labelText: "Shop Address Line 1 *")),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: "City *"))),
                                const SizedBox(width: 10),
                                Expanded(child: TextField(controller: _stateCtrl, decoration: const InputDecoration(labelText: "State *"))),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: TextField(controller: _pincodeCtrl, decoration: const InputDecoration(labelText: "Pincode *"))),
                                const SizedBox(width: 10),
                                Expanded(child: TextField(controller: _gstinCtrl, decoration: const InputDecoration(labelText: "GSTIN (Optional)"))),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Step(
                        title: const Text("Plan Selection (Free Trial Included)"),
                        isActive: _step >= 2,
                        content: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_plans.isEmpty)
                              const Text("Default 14-Day Free Trial will be activated automatically.")
                            else
                              ..._plans.map((p) => RadioListTile<int>(
                                    value: p.id,
                                    groupValue: _selectedPlanId,
                                    onChanged: (v) => setState(() => _selectedPlanId = v),
                                    title: Text("${p.planName} (${p.trialDurationDays}d Free Trial)"),
                                    subtitle: Text("Up to ${p.maxCashierUsers} Cashiers • ${p.maxProducts} Products"),
                                  )),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
