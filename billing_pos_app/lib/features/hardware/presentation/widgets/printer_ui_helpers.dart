import "package:flutter/material.dart";
import "package:google_fonts/google_fonts.dart";
import "../../../../core/theme/app_colors.dart";

/// Consistent SaaS design primitives for ListPos Printer Settings.
class PrinterUiColors {
  static const Color navyHeading = Color(0xFF0F172A);
  static const Color slateBody = Color(0xFF334155);
  static const Color mutedText = Color(0xFF64748B);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color sectionBgLight = Color(0xFFF8FAFC);
}

InputDecoration printerInputDecoration({
  required String hint,
  String? label,
  bool isDark = false,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    hintStyle: GoogleFonts.dmSans(fontSize: 13, color: PrinterUiColors.mutedText),
    labelStyle: GoogleFonts.dmSans(fontSize: 13, fontWeight: FontWeight.w500, color: PrinterUiColors.mutedText),
    floatingLabelStyle: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primaryDark),
    filled: true,
    fillColor: isDark ? const Color(0xFF0F172A) : Colors.white,
    isDense: true,
    constraints: const BoxConstraints(minHeight: 42, maxHeight: 44),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: isDark ? Colors.white24 : PrinterUiColors.borderLight),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: isDark ? Colors.white24 : PrinterUiColors.borderLight),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
  );
}

class CompactSettingToggleRow extends StatelessWidget {
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showDivider;

  const CompactSettingToggleRow({
    super.key,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => onChanged(!value),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : PrinterUiColors.navyHeading,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        description,
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          color: isDark ? Colors.white60 : PrinterUiColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  height: 26,
                  width: 44,
                  child: Transform.scale(
                    scale: 0.78,
                    child: Switch(
                      value: value,
                      onChanged: onChanged,
                      activeThumbColor: Colors.white,
                      activeTrackColor: AppColors.primary,
                      inactiveThumbColor: Colors.white,
                      inactiveTrackColor: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
          ),
      ],
    );
  }
}

class SectionGroupHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionGroupHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 18, color: AppColors.primaryDark),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.dmSans(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : PrinterUiColors.navyHeading,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: GoogleFonts.dmSans(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : PrinterUiColors.mutedText,
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
