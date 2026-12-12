import "package:flutter/material.dart";
import "package:go_router/go_router.dart";
import "../../../core/routing/route_names.dart";
import "../../../core/theme/app_colors.dart";
import "../../../shared/widgets/app_brand_logo.dart";

class PublicWebsiteShell extends StatelessWidget {
  final String currentRoute;
  final Widget child;

  const PublicWebsiteShell({
    super.key,
    required this.currentRoute,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 900;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: isWide ? 48 : 16, vertical: 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.outlineLight)),
            ),
            child: Row(
              children: [
                InkWell(
                  onTap: () => context.go(RouteNames.landing),
                  child: const AppBrandLogo(showText: true, subtitle: "Cloud Retail & POS SaaS"),
                ),
                const Spacer(),
                if (isWide) ...[
                  _NavLink(label: "Home", route: RouteNames.landing, currentRoute: currentRoute),
                  _NavLink(label: "Features", route: RouteNames.features, currentRoute: currentRoute),
                  _NavLink(label: "Pricing", route: RouteNames.pricing, currentRoute: currentRoute),
                  _NavLink(label: "About", route: RouteNames.about, currentRoute: currentRoute),
                  _NavLink(label: "Contact", route: RouteNames.contact, currentRoute: currentRoute),
                  const SizedBox(width: 16),
                ],
                OutlinedButton(
                  onPressed: () => context.go(RouteNames.login),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.outlineLight),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  ),
                  child: const Text("Sign In"),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: () => context.go(RouteNames.register),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: const Text("Start Free Trial"),
                ),
              ],
            ),
          ),
          if (!isWide)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: AppColors.backgroundLight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _NavLink(label: "Home", route: RouteNames.landing, currentRoute: currentRoute),
                    _NavLink(label: "Features", route: RouteNames.features, currentRoute: currentRoute),
                    _NavLink(label: "Pricing", route: RouteNames.pricing, currentRoute: currentRoute),
                    _NavLink(label: "About", route: RouteNames.about, currentRoute: currentRoute),
                    _NavLink(label: "Contact", route: RouteNames.contact, currentRoute: currentRoute),
                  ],
                ),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  child,
                  _buildFooter(context),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          Wrap(
            spacing: 24,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              TextButton(onPressed: () => context.go(RouteNames.landing), child: const Text("Home", style: TextStyle(color: Colors.white70))),
              TextButton(onPressed: () => context.go(RouteNames.features), child: const Text("Features", style: TextStyle(color: Colors.white70))),
              TextButton(onPressed: () => context.go(RouteNames.pricing), child: const Text("Pricing", style: TextStyle(color: Colors.white70))),
              TextButton(onPressed: () => context.go(RouteNames.about), child: const Text("About", style: TextStyle(color: Colors.white70))),
              TextButton(onPressed: () => context.go(RouteNames.contact), child: const Text("Contact", style: TextStyle(color: Colors.white70))),
              TextButton(onPressed: () => context.go(RouteNames.register), child: const Text("Free Trial", style: TextStyle(color: AppColors.primary))),
              TextButton(onPressed: () => context.go(RouteNames.login), child: const Text("Store Login", style: TextStyle(color: Colors.white70))),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            "ListPos SaaS Billing Platform • Designed for Cafes, Food Courts & Ice Cream Counters",
            style: TextStyle(color: Colors.white54, fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  final String label;
  final String route;
  final String currentRoute;

  const _NavLink({required this.label, required this.route, required this.currentRoute});

  @override
  Widget build(BuildContext context) {
    final active = currentRoute == route;
    return TextButton(
      onPressed: () => context.go(route),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? AppColors.primaryDark : AppColors.textSecondary,
        ),
      ),
    );
  }
}
