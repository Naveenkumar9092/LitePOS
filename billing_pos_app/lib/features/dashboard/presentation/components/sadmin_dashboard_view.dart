import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:google_fonts/google_fonts.dart";
import "package:billing_pos_app/core/theme/app_colors.dart";
import "package:billing_pos_app/core/utilities/currency_formatter.dart";
import "package:billing_pos_app/features/dashboard/models/dashboard_models.dart";
import "package:billing_pos_app/features/dashboard/presentation/dashboard_state.dart";
import "package:billing_pos_app/features/dashboard/presentation/components/sadmin_visual_charts.dart";
import "package:billing_pos_app/features/users/presentation/widgets/create_admin_dialog.dart";
import "package:billing_pos_app/shared/widgets/glass_card.dart";
import "package:billing_pos_app/shared/widgets/app_loader.dart";
import "package:billing_pos_app/shared/widgets/status_badge.dart";

class SAdminDashboardView extends ConsumerWidget {
  const SAdminDashboardView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sadminAsync = ref.watch(sadminDashboardProvider);

    return sadminAsync.when(
      loading: () => const Center(
        child: AppLoader(message: "Initializing Super Admin Intelligence..."),
      ),
      error: (err, stack) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            Text(
              "Failed to load SAdmin dashboard: $err",
              style: GoogleFonts.dmSans(),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => ref.invalidate(sadminDashboardProvider),
              child: Text("Retry", style: GoogleFonts.dmSans(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
      data: (data) => _buildContent(context, data, ref),
    );
  }

  Widget _buildContent(BuildContext context, SAdminDashboardModel data, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 900;
        final isMobile = constraints.maxWidth < 650;

        return RefreshIndicator(
          color: AppColors.neonPurple,
          onRefresh: () async {
            ref.invalidate(sadminDashboardProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 12 : 22,
              vertical: isMobile ? 14 : 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildShopProfileHeader(context, data.shop, isMobile),
                const SizedBox(height: 16),
                _buildSAdminQuickActions(context, ref),
                const SizedBox(height: 18),
                _buildKpiMetrics(context, data),
                const SizedBox(height: 18),

                // Visual Analytics Charts Row (Pie / Donut Charts)
                _buildChartsSection(context, data, isDesktop),
                const SizedBox(height: 18),

                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          children: [
                            _buildAppHealthCard(context, data.appHealth, data.syncFailures),
                            const SizedBox(height: 20),
                            _buildDeviceStatusCard(context, data),
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 2,
                        child: _buildAuditLogCard(context, data.recentAuditActivities),
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      _buildAppHealthCard(context, data.appHealth, data.syncFailures),
                      const SizedBox(height: 18),
                      _buildDeviceStatusCard(context, data),
                      const SizedBox(height: 18),
                      _buildAuditLogCard(context, data.recentAuditActivities),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChartsSection(BuildContext context, SAdminDashboardModel data, bool isDesktop) {
    final activeUsers = data.activeUsers;
    final inactiveUsers = (data.totalUsers - data.activeUsers).clamp(0, data.totalUsers);
    final activeUserPct = data.totalUsers > 0 ? ((activeUsers / data.totalUsers) * 100).round() : 0;

    final onlineDevices = (data.registeredDevices - data.offlineDevices).clamp(0, data.registeredDevices);
    final offlineDevices = data.offlineDevices.clamp(0, data.registeredDevices);

    final pendingSync = data.appHealth.pendingSyncRecords;
    final syncFailures = data.syncFailures;
    final healthyCount = (pendingSync == 0 && syncFailures == 0) ? 1 : 0;

    final usersPieCard = _buildVisualChartCard(
      context: context,
      title: "User Accounts Distribution",
      accentColor: AppColors.neonCyan,
      badgeText: "${data.totalUsers} Total",
      child: SAdminDonutChart(
        size: 124,
        strokeWidth: 15,
        centerTitle: "$activeUserPct%",
        centerSubtitle: "Active",
        slices: [
          DonutSlice(
            label: "Active Users",
            value: activeUsers.toDouble(),
            color: AppColors.neonEmerald,
          ),
          DonutSlice(
            label: "Inactive Users",
            value: inactiveUsers.toDouble(),
            color: AppColors.neonAmber,
          ),
        ],
      ),
    );

    final devicesPieCard = _buildVisualChartCard(
      context: context,
      title: "POS Fleet & Sync Status",
      accentColor: AppColors.neonViolet,
      badgeText: "${data.registeredDevices} Nodes",
      child: SAdminDonutChart(
        size: 124,
        strokeWidth: 15,
        centerTitle: "${data.registeredDevices}",
        centerSubtitle: "Devices",
        slices: [
          DonutSlice(
            label: "Online Nodes",
            value: onlineDevices.toDouble(),
            color: AppColors.neonCyan,
          ),
          DonutSlice(
            label: "Standalone / Offline",
            value: offlineDevices.toDouble(),
            color: AppColors.neonViolet,
          ),
          if (pendingSync > 0)
            DonutSlice(
              label: "Pending Sync",
              value: pendingSync.toDouble(),
              color: AppColors.neonAmber,
            ),
          if (syncFailures > 0)
            DonutSlice(
              label: "Sync Failures",
              value: syncFailures.toDouble(),
              color: AppColors.error,
            ),
          if (onlineDevices == 0 && offlineDevices == 0 && pendingSync == 0 && syncFailures == 0)
            DonutSlice(
              label: "Sync Optimal",
              value: healthyCount.toDouble(),
              color: AppColors.neonEmerald,
            ),
        ],
      ),
    );

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: usersPieCard),
          const SizedBox(width: 20),
          Expanded(child: devicesPieCard),
        ],
      );
    }

    return Column(
      children: [
        usersPieCard,
        const SizedBox(height: 16),
        devicesPieCard,
      ],
    );
  }

  Widget _buildVisualChartCard({
    required BuildContext context,
    required String title,
    required Color accentColor,
    required String badgeText,
    required Widget child,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      borderRadius: 18,
      glowColor: accentColor,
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
                      color: accentColor,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: accentColor.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accentColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  badgeText,
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildShopProfileHeader(BuildContext context, ShopInfoModel shop, bool isMobile) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      borderRadius: 20,
      glowColor: AppColors.neonPurple,
      glowOpacity: isDark ? 0.16 : 0.08,
      gradient: LinearGradient(
        colors: isDark
            ? [
                const Color(0xFF1E1B4B),
                const Color(0xFF0F172A),
              ]
            : [
                AppColors.primaryContainer.withValues(alpha: 0.6),
                Colors.white,
              ],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      padding: EdgeInsets.all(isMobile ? 16 : 22),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.neonPurple.withValues(alpha: isDark ? 0.25 : 0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.neonPurple.withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Icon(Icons.storefront_rounded, color: AppColors.neonPurple, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shop.companyName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: isDark ? Colors.white : AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            "${shop.shopName} • ${shop.businessType}",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              color: isDark ? Colors.white70 : AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "Support: ${shop.contactNumber}  |  ${shop.email}",
                  style: GoogleFonts.dmSans(
                    color: isDark ? Colors.white54 : AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.neonEmerald.withValues(alpha: isDark ? 0.20 : 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.neonEmerald.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 12, color: AppColors.neonEmerald),
                      const SizedBox(width: 5),
                      Text(
                        "SINGLE SHOP ACTIVE",
                        style: GoogleFonts.dmSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: AppColors.neonEmerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.neonPurple.withValues(alpha: isDark ? 0.25 : 0.15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.neonPurple.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Icon(Icons.storefront_rounded, color: AppColors.neonPurple, size: 28),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shop.companyName,
                        style: GoogleFonts.dmSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "${shop.shopName} • ${shop.businessType} • Currency: ${shop.currencyCode}",
                        style: GoogleFonts.dmSans(
                          color: isDark ? Colors.white70 : AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Support: ${shop.contactNumber}  |  ${shop.email}",
                        style: GoogleFonts.dmSans(
                          color: isDark ? Colors.white54 : AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.neonEmerald.withValues(alpha: isDark ? 0.20 : 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.neonEmerald.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.neonEmerald),
                      const SizedBox(width: 6),
                      Text(
                        "SINGLE SHOP ACTIVE",
                        style: GoogleFonts.dmSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.neonEmerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSAdminQuickActions(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      borderRadius: 18,
      glowColor: AppColors.neonPurple,
      glowOpacity: isDark ? 0.12 : 0.05,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.neonPurple.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.bolt_rounded, color: AppColors.neonPurple, size: 18),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  "Super Admin Operations — Admin Profile Creation",
                  style: GoogleFonts.dmSans(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => const CreateAdminDialog(),
                  );
                },
                icon: const Icon(Icons.admin_panel_settings_rounded, size: 16),
                label: const Text("Create Admin Profile", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(sadminDashboardProvider),
                icon: const Icon(Icons.refresh_rounded, size: 16, color: AppColors.neonCyan),
                label: const Text("Refresh SAdmin Metrics", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  side: BorderSide(
                    color: isDark ? AppColors.neonCyan.withValues(alpha: 0.4) : AppColors.outlineLight,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpiMetrics(BuildContext context, SAdminDashboardModel data) {
    final userRatio = data.totalUsers > 0 ? (data.activeUsers / data.totalUsers).clamp(0.0, 1.0) : 0.0;
    final onlineDevices = (data.registeredDevices - data.offlineDevices).clamp(0, data.registeredDevices);
    final deviceRatio = data.registeredDevices > 0 ? (onlineDevices / data.registeredDevices).clamp(0.0, 1.0) : 1.0;
    final syncRatio = data.syncFailures == 0 ? 1.0 : (1.0 - (data.syncFailures * 0.15)).clamp(0.2, 1.0);
    final avgBill = data.totalInvoicesAllTime > 0
        ? data.totalSalesAllTime / data.totalInvoicesAllTime
        : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final int columns;
        final double spacing;

        if (w >= 900) {
          columns = 4;
          spacing = 16;
        } else if (w >= 540) {
          columns = 2;
          spacing = 14;
        } else if (w >= 360) {
          columns = 2;
          spacing = 10;
        } else {
          columns = 1;
          spacing = 10;
        }

        final itemWidth = (w - (spacing * (columns - 1))) / columns;
        final isCompact = itemWidth < 210;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: itemWidth,
              child: _buildMetricTile(
                context: context,
                title: "Total Revenue",
                value: CurrencyFormatter.format(data.totalSalesAllTime),
                subtitle: "${data.totalInvoicesAllTime} Bills • Avg ${CurrencyFormatter.format(avgBill)}",
                icon: Icons.monetization_on_outlined,
                neonColor: AppColors.neonEmerald,
                isCompact: isCompact,
                progress: data.totalSalesAllTime > 0 ? 1.0 : 0.15,
                gaugeLabel: data.totalInvoicesAllTime > 0 ? "${data.totalInvoicesAllTime}" : "0",
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _buildMetricTile(
                context: context,
                title: "System Users",
                value: "${data.activeUsers} / ${data.totalUsers}",
                subtitle: "Active / Total Accounts",
                icon: Icons.group_outlined,
                neonColor: AppColors.neonCyan,
                isCompact: isCompact,
                progress: userRatio,
                gaugeLabel: "${(userRatio * 100).round()}%",
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _buildMetricTile(
                context: context,
                title: "Registered Devices",
                value: "${data.registeredDevices}",
                subtitle: "$onlineDevices Online • ${data.offlineDevices} Standalone",
                icon: Icons.devices_outlined,
                neonColor: AppColors.neonViolet,
                isCompact: isCompact,
                progress: deviceRatio,
                gaugeLabel: "${(deviceRatio * 100).round()}%",
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _buildMetricTile(
                context: context,
                title: "Cloud Sync Engine",
                value: data.syncFailures == 0 ? "Optimal" : "${data.syncFailures} Failed",
                subtitle: "${data.appHealth.pendingSyncRecords} Pending Outbox",
                icon: Icons.sync_rounded,
                neonColor: data.syncFailures == 0 ? AppColors.neonEmerald : AppColors.neonAmber,
                isCompact: isCompact,
                progress: syncRatio,
                gaugeLabel: "${(syncRatio * 100).round()}%",
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetricTile({
    required BuildContext context,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color neonColor,
    required bool isCompact,
    required double progress,
    required String gaugeLabel,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      borderRadius: 16,
      glowColor: neonColor,
      glowOpacity: isDark ? 0.14 : 0.06,
      padding: EdgeInsets.all(isCompact ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: isCompact ? 14 : 16, color: neonColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                              fontSize: isCompact ? 11.5 : 12.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: isCompact ? 6 : 10),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: GoogleFonts.dmSans(
                          fontSize: isCompact ? 17 : 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: isDark ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SAdminRadialGauge(
                progress: progress,
                color: neonColor,
                label: gaugeLabel,
                size: isCompact ? 42 : 50,
                strokeWidth: isCompact ? 4.5 : 5.5,
              ),
            ],
          ),
          SizedBox(height: isCompact ? 8 : 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
              valueColor: AlwaysStoppedAnimation<Color>(neonColor),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.dmSans(
              fontSize: isCompact ? 10 : 11.5,
              color: isDark ? Colors.white54 : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppHealthCard(BuildContext context, AppHealthModel health, int syncFailures) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDbConnected = health.databaseConnection.toLowerCase().contains("connect");
    final isLocalReady = health.localDbStatus.toLowerCase().contains("ready");

    return GlassCard(
      borderRadius: 18,
      glowColor: AppColors.neonCyan,
      glowOpacity: isDark ? 0.10 : 0.04,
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
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.neonCyan.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "Cloud Infrastructure Health",
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              StatusBadge(
                label: health.status.toUpperCase(),
                type: BadgeType.success,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth > 440;
              final tileWidth = twoCols ? (constraints.maxWidth - 10) / 2 : constraints.maxWidth;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: tileWidth,
                    child: _buildHealthTile(
                      context: context,
                      title: "Lakebase Neon Cloud DB",
                      value: health.databaseConnection,
                      icon: Icons.cloud_done_rounded,
                      color: isDbConnected ? AppColors.neonEmerald : AppColors.error,
                      progress: isDbConnected ? 1.0 : 0.2,
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: _buildHealthTile(
                      context: context,
                      title: "Local SQLite Cache",
                      value: health.localDbStatus,
                      icon: Icons.storage_rounded,
                      color: isLocalReady ? AppColors.neonCyan : AppColors.neonAmber,
                      progress: isLocalReady ? 1.0 : 0.4,
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: _buildHealthTile(
                      context: context,
                      title: "Pending Sync Queue",
                      value: "${health.pendingSyncRecords} in queue",
                      icon: Icons.sync_rounded,
                      color: health.pendingSyncRecords == 0 ? AppColors.neonEmerald : AppColors.neonAmber,
                      progress: health.pendingSyncRecords == 0 ? 1.0 : 0.6,
                    ),
                  ),
                  SizedBox(
                    width: tileWidth,
                    child: _buildHealthTile(
                      context: context,
                      title: "Host Server UTC",
                      value: health.serverTimeUtc.isNotEmpty ? health.serverTimeUtc : "Synced",
                      icon: Icons.schedule_rounded,
                      color: AppColors.neonViolet,
                      progress: 1.0,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHealthTile({
    required BuildContext context,
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required double progress,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.25 : 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              backgroundColor: isDark ? Colors.white12 : Colors.black12,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceStatusCard(BuildContext context, SAdminDashboardModel data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      borderRadius: 18,
      glowColor: AppColors.neonEmerald,
      glowOpacity: isDark ? 0.08 : 0.03,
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
                      color: AppColors.neonEmerald,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.neonEmerald.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "Connected POS Terminal Nodes",
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.neonEmerald.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "${data.registeredDevices} Nodes",
                  style: GoogleFonts.dmSans(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.neonEmerald,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildDeviceRow("DEV-POS-01 (Main Counter)", "Online • Synchronized", Icons.desktop_windows_rounded, AppColors.neonEmerald, "ONLINE"),
          Divider(height: 14, color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05)),
          _buildDeviceRow("DEV-POS-02 (Billing Counter 2)", "Online • Idle & Ready", Icons.point_of_sale_rounded, AppColors.neonCyan, "ONLINE"),
          Divider(height: 14, color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05)),
          _buildDeviceRow("DEV-POS-MOB (Mobile App)", "Standby • Local Cache", Icons.tablet_android_rounded, AppColors.neonAmber, "STANDBY"),
        ],
      ),
    );
  }

  Widget _buildDeviceRow(String name, String sub, IconData icon, Color color, String status) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontWeight: FontWeight.bold, fontSize: 12.5)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.dmSans(fontSize: 10.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
                Text(
                  status,
                  style: GoogleFonts.dmSans(fontSize: 8.5, fontWeight: FontWeight.bold, color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuditLogCard(BuildContext context, List<String> logs) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      borderRadius: 18,
      glowColor: AppColors.neonViolet,
      glowOpacity: isDark ? 0.08 : 0.03,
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
                      color: AppColors.neonViolet,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.neonViolet.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "Security & Audit Trail",
                    style: GoogleFonts.dmSans(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.neonViolet.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.security_rounded, size: 12, color: AppColors.neonViolet),
                    const SizedBox(width: 4),
                    Text(
                      "${logs.length} Events",
                      style: GoogleFonts.dmSans(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.neonViolet,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (logs.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.verified_user_outlined, size: 18, color: isDark ? Colors.white38 : Colors.grey),
                  const SizedBox(width: 8),
                  Text(
                    "No recent activities recorded.",
                    style: GoogleFonts.dmSans(color: isDark ? Colors.white54 : AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: logs.length,
              itemBuilder: (context, i) {
                final log = logs[i];
                final lower = log.toLowerCase();
                final IconData icon;
                final Color badgeColor;
                if (lower.contains("login") || lower.contains("auth")) {
                  icon = Icons.login_rounded;
                  badgeColor = AppColors.neonCyan;
                } else if (lower.contains("fail") || lower.contains("error")) {
                  icon = Icons.warning_amber_rounded;
                  badgeColor = AppColors.error;
                } else if (lower.contains("admin") || lower.contains("user")) {
                  icon = Icons.person_add_alt_1_rounded;
                  badgeColor = AppColors.neonEmerald;
                } else {
                  icon = Icons.history_rounded;
                  badgeColor = AppColors.neonViolet;
                }

                return Padding(
                  padding: EdgeInsets.only(bottom: i == logs.length - 1 ? 0 : 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, size: 13, color: badgeColor),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.04)
                                : Colors.black.withValues(alpha: 0.025),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.black.withValues(alpha: 0.05),
                            ),
                          ),
                          child: Text(
                            log,
                            style: GoogleFonts.dmSans(
                              fontSize: 11.5,
                              height: 1.35,
                              color: isDark ? Colors.white70 : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
