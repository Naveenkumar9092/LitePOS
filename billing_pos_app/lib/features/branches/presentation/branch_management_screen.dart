import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../core/constants/api_endpoints.dart";
import "../../../core/theme/app_colors.dart";
import "../../company/data/company_repository.dart";

class BranchItemModel {
  final int shopId;
  final int companyId;
  final String shopName;
  final String addressLine1;
  final String city;
  final String state;
  final String pincode;
  final String contactNumber;
  final String email;
  final String currencyCode;
  final String timeZone;
  final bool isDefault;
  final bool isActive;

  BranchItemModel({
    required this.shopId,
    required this.companyId,
    required this.shopName,
    required this.addressLine1,
    required this.city,
    required this.state,
    required this.pincode,
    required this.contactNumber,
    required this.email,
    required this.currencyCode,
    required this.timeZone,
    required this.isDefault,
    required this.isActive,
  });

  factory BranchItemModel.fromJson(Map<String, dynamic> json) {
    return BranchItemModel(
      shopId: (json["shopId"] as num?)?.toInt() ?? 0,
      companyId: (json["companyId"] as num?)?.toInt() ?? 0,
      shopName: json["shopName"]?.toString() ?? "",
      addressLine1: json["addressLine1"]?.toString() ?? "",
      city: json["city"]?.toString() ?? "",
      state: json["state"]?.toString() ?? "",
      pincode: json["pincode"]?.toString() ?? "",
      contactNumber: json["contactNumber"]?.toString() ?? "",
      email: json["email"]?.toString() ?? "",
      currencyCode: json["currencyCode"]?.toString() ?? "INR",
      timeZone: json["timeZone"]?.toString() ?? "Asia/Kolkata",
      isDefault: json["isDefault"] as bool? ?? false,
      isActive: json["isActive"] as bool? ?? true,
    );
  }
}

class BranchManagementScreen extends ConsumerStatefulWidget {
  const BranchManagementScreen({super.key});

  @override
  ConsumerState<BranchManagementScreen> createState() => _BranchManagementScreenState();
}

class _BranchManagementScreenState extends ConsumerState<BranchManagementScreen> {
  bool _isLoading = true;
  String? _error;
  List<BranchItemModel> _branches = [];

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioClientProvider);
      final res = await dio.get<List<BranchItemModel>>(
        ApiEndpoints.branches,
        fromJson: (data) => (data as List<dynamic>)
            .map((e) => BranchItemModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
      if (!mounted) return;
      if (res.success && res.data != null) {
        setState(() {
          _branches = res.data!;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res.message.isNotEmpty ? res.message : "Failed to load branches.";
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _showBranchDialog([BranchItemModel? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.shopName ?? "");
    final addrCtrl = TextEditingController(text: existing?.addressLine1 ?? "");
    final cityCtrl = TextEditingController(text: existing?.city ?? "");
    final stateCtrl = TextEditingController(text: existing?.state ?? "Tamil Nadu");
    final pinCtrl = TextEditingController(text: existing?.pincode ?? "600001");
    final phoneCtrl = TextEditingController(text: existing?.contactNumber ?? "");
    final emailCtrl = TextEditingController(text: existing?.email ?? "");
    bool isDefault = existing?.isDefault ?? false;
    bool isActive = existing?.isActive ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? "Create New Branch" : "Edit Branch #${existing.shopId}",
            style: GoogleFonts.dmSans(fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: "Branch Name *"),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addrCtrl,
                    decoration: const InputDecoration(labelText: "Address Line 1 *"),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(labelText: "City *"),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: stateCtrl,
                          decoration: const InputDecoration(labelText: "State *"),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pinCtrl,
                          decoration: const InputDecoration(labelText: "Pincode *"),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          decoration: const InputDecoration(labelText: "Contact Number *"),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: "Branch Email *"),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text("Default Branch"),
                    value: isDefault,
                    onChanged: (v) => setDialogState(() => isDefault = v),
                  ),
                  if (existing != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text("Active"),
                      value: isActive,
                      onChanged: (v) => setDialogState(() => isActive = v),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text("Cancel"),
            ),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty ||
                    addrCtrl.text.trim().isEmpty ||
                    cityCtrl.text.trim().isEmpty) {
                  return;
                }
                final dio = ref.read(dioClientProvider);
                final payload = {
                  "shopName": nameCtrl.text.trim(),
                  "addressLine1": addrCtrl.text.trim(),
                  "city": cityCtrl.text.trim(),
                  "state": stateCtrl.text.trim(),
                  "pincode": pinCtrl.text.trim(),
                  "country": "India",
                  "contactNumber": phoneCtrl.text.trim(),
                  "email": emailCtrl.text.trim(),
                  "timeZone": "Asia/Kolkata",
                  "currencyCode": "INR",
                  "isDefault": isDefault,
                  if (existing != null) "isActive": isActive,
                };
                final res = existing == null
                    ? await dio.post(ApiEndpoints.branches, data: payload)
                    : await dio.put("${ApiEndpoints.branches}/${existing.shopId}", data: payload);
                if (ctx.mounted && res.success) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: Text(existing == null ? "Create Branch" : "Save Changes"),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await _loadBranches();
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Branch Management",
                      style: GoogleFonts.dmSans(fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      "Create and manage company branches (BranchId generated by backend)",
                      style: GoogleFonts.dmSans(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _loadBranches,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: "Refresh",
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _showBranchDialog(),
                icon: const Icon(Icons.add_business_rounded),
                label: const Text("Add Branch"),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.error)))
                    : _branches.isEmpty
                        ? const Center(child: Text("No branches found for this company."))
                        : ListView.separated(
                            itemCount: _branches.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, idx) {
                              final b = _branches[idx];
                              return Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: b.isActive
                                        ? AppColors.primary.withValues(alpha: 0.12)
                                        : Colors.grey.shade200,
                                    child: Icon(
                                      Icons.storefront_rounded,
                                      color: b.isActive ? AppColors.primary : Colors.grey,
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Text(b.shopName, style: GoogleFonts.dmSans(fontWeight: FontWeight.w700)),
                                      const SizedBox(width: 8),
                                      Chip(
                                        label: Text("Branch #${b.shopId}", style: const TextStyle(fontSize: 11)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      if (b.isDefault) ...[
                                        const SizedBox(width: 6),
                                        const Chip(
                                          label: Text("Default", style: TextStyle(fontSize: 11)),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text("${b.addressLine1}, ${b.city}, ${b.state} - ${b.pincode} • ${b.contactNumber}"),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Chip(
                                        label: Text(b.isActive ? "Active" : "Inactive"),
                                        backgroundColor: b.isActive
                                            ? AppColors.successContainer
                                            : AppColors.errorContainer,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () => _showBranchDialog(b),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
