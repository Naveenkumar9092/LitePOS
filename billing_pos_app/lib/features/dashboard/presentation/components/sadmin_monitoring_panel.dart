import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:google_fonts/google_fonts.dart";
import "package:billing_pos_app/core/theme/app_colors.dart";
import "package:billing_pos_app/features/dashboard/models/dashboard_models.dart";
import "package:billing_pos_app/features/dashboard/models/sadmin_monitoring_models.dart";
import "package:billing_pos_app/features/dashboard/presentation/dashboard_state.dart";
import "package:billing_pos_app/features/dashboard/presentation/components/sadmin_visual_charts.dart";
import "package:billing_pos_app/shared/widgets/glass_card.dart";

/// Read-only SAdmin Platform Monitoring Panel covering:
/// 1. Application Monitoring
/// 2. Company & Branch Operational Monitoring
/// 3. API & System Health Monitoring
/// 4. Login History & Session Status
/// 5. Administrative Audit Logs
class SAdminMonitoringPanel extends ConsumerStatefulWidget {
  final SAdminDashboardModel? dashboard;

  const SAdminMonitoringPanel({
    super.key,
    this.dashboard,
  });

  @override
  ConsumerState<SAdminMonitoringPanel> createState() => _SAdminMonitoringPanelState();
}

class _SAdminMonitoringPanelState extends ConsumerState<SAdminMonitoringPanel> {
  int _selectedTab = 0;

  static const _tabs = [
    ("Apps & Branches", Icons.apps_rounded),
    ("API & System", Icons.speed_rounded),
    ("Login History", Icons.login_rounded),
    ("Audit Logs", Icons.history_edu_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overviewAsync = ref.watch(sadminMonitoringOverviewProvider);
    final loginAsync = ref.watch(sadminLoginHistoryProvider);
    final auditAsync = ref.watch(sadminAuditLogsProvider);

    return GlassCard(
      borderRadius: 18,
      glowColor: AppColors.neonCyan,
      glowOpacity: isDark ? 0.12 : 0.05,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppColors.neonCyan,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "Platform Monitoring (Read-Only)",
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.neonCyan),
                tooltip: "Refresh Monitoring Telemetry",
                onPressed: () {
                  ref.invalidate(sadminMonitoringOverviewProvider);
                  ref.invalidate(sadminLoginHistoryProvider);
                  ref.invalidate(sadminAuditLogsProvider);
                },
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Material Chip Tabs
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_tabs.length, (index) {
              final (label, icon) = _tabs[index];
              final selected = _selectedTab == index;
              return ChoiceChip(
                avatar: Icon(
                  icon,
                  size: 15,
                  color: selected ? Colors.white : AppColors.neonCyan,
                ),
                label: Text(
                  label,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Colors.white
                        : (isDark ? Colors.white70 : AppColors.textPrimary),
                  ),
                ),
                selected: selected,
                selectedColor: AppColors.primary,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04),
                onSelected: (_) => setState(() => _selectedTab = index),
              );
            }),
          ),
          const SizedBox(height: 16),

          if (_selectedTab == 0)
            _buildAppsAndBranchesTab(
              context,
              overviewAsync.valueOrNull ?? _buildFallbackOverview(),
              overviewAsync.isLoading,
              isDark,
            )
          else if (_selectedTab == 1)
            _buildApiAndSystemTab(
              context,
              overviewAsync.valueOrNull ?? _buildFallbackOverview(),
              isDark,
            )
          else if (_selectedTab == 2)
            _buildLoginHistoryTab(context, loginAsync.valueOrNull ?? const [], isDark)
          else
            _buildAuditLogsTab(context, auditAsync.valueOrNull ?? const [], isDark),
        ],
      ),
    );
  }

  SAdminPlatformMonitoringOverview? _buildFallbackOverview() {
    final d = widget.dashboard;
    if (d == null) return null;

    return SAdminPlatformMonitoringOverview(
      applications: const [
        ApplicationMonitoringItem(
          appId: 1,
          appName: "LitePOS",
          appCode: "LITEPOS",
          isActive: true,
          version: "1.0.0",
          companyCount: 1,
        ),
      ],
      companyBranch: CompanyBranchMonitoring(
        totalCompanies: 1,
        activeCompanies: 1,
        inactiveCompanies: 0,
        totalBranches: d.registeredDevices > 0 ? 1 : 1,
        activeBranches: 1,
        inactiveBranches: 0,
        companies: [
          CompanyOperationalSummary(
            companyId: d.shop.companyId,
            companyName: d.shop.companyName.isNotEmpty ? d.shop.companyName : "LitePOS Enterprise",
            isActive: true,
            totalBranches: 1,
            activeBranches: 1,
            inactiveBranches: 0,
          ),
        ],
      ),
      apiHealth: const ApiMonitoringMetrics(
        totalRequests: 0,
        failedRequests: 0,
        averageResponseMs: 0,
        endpoints: [],
      ),
      systemHealth: SystemMonitoringStatus(
        databaseConnected: d.appHealth.databaseConnection.toLowerCase().contains("connect"),
        databaseProvider: d.appHealth.databaseConnection,
        environment: "Cloud",
        version: "1.0.0",
        uptime: "Online",
        backgroundJobStatus: "Operational",
        alerts: d.syncFailures > 0 ? ["${d.syncFailures} sync failure(s) detected"] : const [],
      ),
    );
  }

  Widget _buildAppsAndBranchesTab(
    BuildContext context,
    SAdminPlatformMonitoringOverview? overview,
    bool isLoading,
    bool isDark,
  ) {
    if (overview == null) {
      return isLoading
          ? const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2)))
          : _emptyState("Monitoring telemetry syncing from server...", isDark);
    }

    final cb = overview.companyBranch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Applications Summary
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: overview.applications.map((app) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : AppColors.primaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.neonCyan.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    app.isActive ? Icons.verified_rounded : Icons.pause_circle_outline,
                    size: 18,
                    color: app.isActive ? AppColors.neonEmerald : AppColors.neonAmber,
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${app.appName} (v${app.version})",
                        style: GoogleFonts.dmSans(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      Text(
                        "${app.companyCount} Companies • ${app.isActive ? 'ACTIVE' : 'INACTIVE'}",
                        style: GoogleFonts.dmSans(fontSize: 10.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Company & Branch Donut Charts
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > 620;
            final companyDonut = SAdminDonutChart(
              size: 110,
              strokeWidth: 13,
              centerTitle: "${cb.totalCompanies}",
              centerSubtitle: "Companies",
              slices: [
                DonutSlice(label: "Active", value: cb.activeCompanies.toDouble(), color: AppColors.neonEmerald),
                DonutSlice(label: "Inactive", value: cb.inactiveCompanies.toDouble(), color: AppColors.neonAmber),
              ],
            );
            final branchDonut = SAdminDonutChart(
              size: 110,
              strokeWidth: 13,
              centerTitle: "${cb.totalBranches}",
              centerSubtitle: "Branches",
              slices: [
                DonutSlice(label: "Active", value: cb.activeBranches.toDouble(), color: AppColors.neonCyan),
                DonutSlice(label: "Inactive", value: cb.inactiveBranches.toDouble(), color: AppColors.error),
              ],
            );

            if (wide) {
              return Row(
                children: [
                  Expanded(child: companyDonut),
                  const SizedBox(width: 16),
                  Expanded(child: branchDonut),
                ],
              );
            }
            return Column(
              children: [
                companyDonut,
                const SizedBox(height: 14),
                branchDonut,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildApiAndSystemTab(
    BuildContext context,
    SAdminPlatformMonitoringOverview? overview,
    bool isDark,
  ) {
    if (overview == null) {
      return _emptyState("API telemetry not loaded yet.", isDark);
    }

    final api = overview.apiHealth;
    final sys = overview.systemHealth;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            _statPill("API Requests", "${api.totalRequests}", AppColors.neonCyan, isDark),
            _statPill("Failed Requests", "${api.failedRequests}", api.failedRequests > 0 ? AppColors.error : AppColors.neonEmerald, isDark),
            _statPill("Avg Latency", "${api.averageResponseMs} ms", AppColors.neonViolet, isDark),
            _statPill("DB Provider", sys.databaseProvider, sys.databaseConnected ? AppColors.neonEmerald : AppColors.error, isDark),
            _statPill("Uptime", sys.uptime, AppColors.neonCyan, isDark),
            _statPill("Background Jobs", sys.backgroundJobStatus, AppColors.neonEmerald, isDark),
          ],
        ),
        if (sys.alerts.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...sys.alerts.map((a) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 15, color: AppColors.neonAmber),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(a, style: GoogleFonts.dmSans(fontSize: 12, color: AppColors.neonAmber)),
                    ),
                  ],
                ),
              )),
        ],
        if (api.endpoints.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            "Top Monitored Endpoints",
            style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...api.endpoints.take(6).map((ep) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.neonCyan.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        ep.method,
                        style: GoogleFonts.dmSans(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.neonCyan),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ep.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dmSans(fontSize: 11.5),
                      ),
                    ),
                    Text(
                      "${ep.requestCount} req • ${ep.avgResponseMs}ms",
                      style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              )),
        ],
      ],
    );
  }

  Widget _buildLoginHistoryTab(BuildContext context, List<LoginHistoryItem> items, bool isDark) {
    if (items.isEmpty) {
      return _emptyState("No login history records available.", isDark);
    }

    return Column(
      children: items.take(8).map((item) {
        final color = item.isSuccess ? AppColors.neonEmerald : AppColors.error;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.025),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(
                  item.isSuccess ? Icons.check_circle_outline : Icons.error_outline,
                  size: 16,
                  color: color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${item.username} (${item.userRole}) • Co#${item.companyId ?? '-'} / Br#${item.branchId ?? '-'}",
                        style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        "IP: ${item.ipAddress ?? 'N/A'} • Device: ${item.deviceId ?? 'Web'} • ${item.loginAtUtc}",
                        style: GoogleFonts.dmSans(fontSize: 10.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.sessionStatus,
                    style: GoogleFonts.dmSans(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAuditLogsTab(BuildContext context, List<PlatformAuditLogItem> items, bool isDark) {
    if (items.isEmpty) {
      return _emptyState("No administrative audit logs recorded yet.", isDark);
    }

    return Column(
      children: items.take(8).map((log) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.025),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.neonViolet.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "${log.action} • ${log.targetEntity}",
                      style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.neonViolet),
                    ),
                    Text(
                      "${log.actorUsername} (${log.actorRole})",
                      style: GoogleFonts.dmSans(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                if (log.updatedValues != null && log.updatedValues!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      log.previousValues != null
                          ? "${log.previousValues}  →  ${log.updatedValues}"
                          : log.updatedValues!,
                      style: GoogleFonts.dmSans(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _statPill(String label, String val, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: GoogleFonts.dmSans(fontSize: 10.5, color: AppColors.textSecondary)),
          Text(val, style: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  Widget _emptyState(String message, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        message,
        style: GoogleFonts.dmSans(fontSize: 12, color: AppColors.textSecondary),
      ),
    );
  }
}
