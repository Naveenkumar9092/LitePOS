import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../core/constants/api_endpoints.dart";
import "../../../core/theme/app_colors.dart";
import "../../company/data/company_repository.dart";

class SAdminPlatformManagementScreen extends ConsumerStatefulWidget {
  const SAdminPlatformManagementScreen({super.key});

  @override
  ConsumerState<SAdminPlatformManagementScreen> createState() =>
      _SAdminPlatformManagementScreenState();
}

class _SAdminPlatformManagementScreenState
    extends ConsumerState<SAdminPlatformManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _apps = [];
  List<Map<String, dynamic>> _companies = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioClientProvider);
      final appsRes = await dio.get<List<dynamic>>(ApiEndpoints.applications);
      final compRes = await dio.get<List<dynamic>>(ApiEndpoints.companiesAll);
      if (!mounted) return;
      setState(() {
        _apps = (appsRes.data ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _companies = (compRes.data ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _showAppDialog([Map<String, dynamic>? existing]) async {
    final nameCtrl = TextEditingController(text: existing?["appName"]?.toString() ?? "");
    final codeCtrl = TextEditingController(text: existing?["appCode"]?.toString() ?? "");
    final descCtrl = TextEditingController(text: existing?["description"]?.toString() ?? "");
    final gstCtrl = TextEditingController(
      text: (existing?["defaultGstRate"] ?? 5.0).toString(),
    );
    bool isActive = existing?["isActive"] as bool? ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? "Register Application" : "Update Application"),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: "Application Name *"),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  enabled: existing == null,
                  decoration: const InputDecoration(labelText: "Application Code *"),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: "Description"),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: gstCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: "Default GST Rate (%)"),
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
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Cancel")),
            FilledButton(
              onPressed: () async {
                final dio = ref.read(dioClientProvider);
                final rate = double.tryParse(gstCtrl.text.trim()) ?? 5.0;
                final res = existing == null
                    ? await dio.post(ApiEndpoints.applications, data: {
                        "appName": nameCtrl.text.trim(),
                        "appCode": codeCtrl.text.trim(),
                        "description": descCtrl.text.trim(),
                        "defaultCurrencyCode": "INR",
                        "defaultTimeZone": "Asia/Kolkata",
                        "defaultGstRate": rate,
                      })
                    : await dio.put("${ApiEndpoints.applications}/${existing["id"]}", data: {
                        "appName": nameCtrl.text.trim(),
                        "description": descCtrl.text.trim(),
                        "defaultCurrencyCode": existing["defaultCurrencyCode"] ?? "INR",
                        "defaultTimeZone": existing["defaultTimeZone"] ?? "Asia/Kolkata",
                        "defaultGstRate": rate,
                        "isActive": isActive,
                      });
                if (ctx.mounted && res.success) Navigator.pop(ctx, true);
              },
              child: Text(existing == null ? "Create" : "Save"),
            ),
          ],
        ),
      ),
    );
    if (saved == true) await _loadAll();
  }

  Future<void> _toggleCompanyStatus(int companyId, bool nextActive) async {
    final dio = ref.read(dioClientProvider);
    final res = await dio.patch(
      "/company/$companyId/status",
      data: {"isActive": nextActive},
    );
    if (res.success) await _loadAll();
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
                      "Platform Applications & Companies",
                      style: GoogleFonts.dmSans(fontSize: 22, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      "SAdmin platform-level management (billing operations restricted)",
                      style: GoogleFonts.dmSans(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(onPressed: _loadAll, icon: const Icon(Icons.refresh_rounded)),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _showAppDialog(),
                icon: const Icon(Icons.add_box_rounded),
                label: const Text("New App"),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TabBar(
            controller: _tabController,
            tabs: [
              Tab(text: "Applications (${_apps.length})"),
              Tab(text: "Companies (${_companies.length})"),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.error)))
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          ListView.separated(
                            itemCount: _apps.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final a = _apps[i];
                              final active = a["isActive"] as bool? ?? true;
                              return Card(
                                child: ListTile(
                                  leading: const Icon(Icons.apps_rounded, color: AppColors.primary),
                                  title: Text("${a["appName"]} (${a["appCode"]})"),
                                  subtitle: Text(
                                    "Companies: ${a["companyCount"] ?? 0} • GST: ${a["defaultGstRate"]}% • ${a["defaultCurrencyCode"]}",
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Chip(
                                        label: Text(active ? "Active" : "Inactive"),
                                        backgroundColor: active
                                            ? AppColors.successContainer
                                            : AppColors.errorContainer,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () => _showAppDialog(a),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          ListView.separated(
                            itemCount: _companies.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final c = _companies[i];
                              final cid = (c["companyId"] as num?)?.toInt() ?? 0;
                              final active = c["isActive"] as bool? ?? true;
                              return Card(
                                child: ListTile(
                                  leading: const Icon(Icons.business_rounded, color: AppColors.primary),
                                  title: Text("${c["companyName"]} (#$cid)"),
                                  subtitle: Text("${c["email"] ?? ""} • ${c["mobileNumber"] ?? ""}"),
                                  trailing: Switch(
                                    value: active,
                                    onChanged: (v) => _toggleCompanyStatus(cid, v),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}
