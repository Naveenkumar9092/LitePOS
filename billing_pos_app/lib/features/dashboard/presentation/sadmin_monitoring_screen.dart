import "dart:ui";
import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:google_fonts/google_fonts.dart";
import "package:billing_pos_app/core/theme/app_colors.dart";
import "package:billing_pos_app/shared/widgets/neon_ambient_background.dart";
import "components/sadmin_monitoring_panel.dart";
import "dashboard_state.dart";

/// Dedicated SAdmin Platform Monitoring screen (Read-Only).
/// Accessible as a standalone option in the SAdmin sidebar navigation.
class SAdminMonitoringScreen extends ConsumerWidget {
  const SAdminMonitoringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sadminAsync = ref.watch(sadminDashboardProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(62),
        child: ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: AppBar(
              backgroundColor: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.78)
                  : Colors.white.withValues(alpha: 0.85),
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.neonCyan.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(Icons.monitor_heart_rounded, color: AppColors.neonCyan, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "Platform Monitoring",
                    style: GoogleFonts.dmSans(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.neonPurple.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.neonPurple.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      "READ-ONLY",
                      style: GoogleFonts.dmSans(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.neonPurple,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  tooltip: "Refresh Monitoring",
                  onPressed: () {
                    ref.invalidate(sadminDashboardProvider);
                    ref.invalidate(sadminMonitoringOverviewProvider);
                    ref.invalidate(sadminLoginHistoryProvider);
                    ref.invalidate(sadminAuditLogsProvider);
                  },
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
      body: NeonAmbientBackground(
        child: RefreshIndicator(
          color: AppColors.neonCyan,
          onRefresh: () async {
            ref.invalidate(sadminDashboardProvider);
            ref.invalidate(sadminMonitoringOverviewProvider);
            ref.invalidate(sadminLoginHistoryProvider);
            ref.invalidate(sadminAuditLogsProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: SAdminMonitoringPanel(dashboard: sadminAsync.valueOrNull),
          ),
        ),
      ),
    );
  }
}
