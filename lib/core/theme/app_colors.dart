import 'package:flutter/material.dart';

/// YanoClub brand tokens, lifted from the web app
/// (resources/views/frontend/layout/landing.blade.php and the customer views).
///
/// Brand gradient: linear-gradient(135deg, #0a9ef3 0%, #07c0d0 55%, #05d4a0 100%)
class AppColors {
  AppColors._();

  // Brand
  static const Color blue = Color(0xFF0A9EF3);
  static const Color blueDeep = Color(0xFF0B78C6);
  static const Color cyan = Color(0xFF07C0D0);
  static const Color mint = Color(0xFF05D4A0);
  static const Color green = Color(0xFF00C688);
  static const Color teal = Color(0xFF00BFA5);
  static const Color royal = Color(0xFF2563EB);

  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [blue, cyan, mint],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient brandGradientSoft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x1F0A9EF3), Color(0x1F07C0D0)],
  );

  static const LinearGradient greenGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [green, teal],
  );

  // Slate neutrals (Tailwind scale used across the web app)
  static const Color slate900 = Color(0xFF0F172A);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate50 = Color(0xFFF8FAFC);

  // Semantic
  static const Color success = Color(0xFF059669);
  static const Color successSoft = Color(0xFFECFDF5);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFFF7ED);
  static const Color danger = Color(0xFFEF4444);
  static const Color dangerSoft = Color(0xFFFEF2F2);
  static const Color infoSoft = Color(0xFFEFF6FF);
  static const Color voucherRed = Color(0xFFE11D48);
  static const Color pink = Color(0xFFDB2777);
  static const Color purple = Color(0xFF9333EA);
  static const Color amber = Color(0xFFF59E0B);

  static const Color background = Color(0xFFF5F7FB);
  static const Color hairline = Color(0xFFE9EDF3);
  static const Color surface = Colors.white;
}
