import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Window width from which the merchant side uses the full-width desktop layout.
/// Below it (phones, tablets) every screen is exactly the mobile one.
const double kDesktopBreakpoint = 1100;

/// Width of a phone-designed page when it is shown on the desktop.
const double kDesktopPageWidth = 480;

/// The page behind the desktop panels.
const Color kDeskBackground = Color(0xFFEFF3F8);

/// True inside the merchant desktop shell. Screens ask this, not the window width, so a screen
/// kept alive in another tab never flips to its mobile layout (and loses its state) when the
/// shell gives the visible tab a narrower column.
class DesktopScope extends InheritedWidget {
  const DesktopScope({super.key, required this.desktop, required super.child});
  final bool desktop;

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DesktopScope>()?.desktop ?? false;

  @override
  bool updateShouldNotify(DesktopScope old) => old.desktop != desktop;
}

/// Shows a phone-designed page as a centred panel when the window is desktop sized;
/// returns it untouched otherwise (and inside the phone frame, whose width is small).
class DesktopCentered extends StatelessWidget {
  const DesktopCentered({super.key, required this.child, this.width = kDesktopPageWidth});
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width < kDesktopBreakpoint) return child;
    final height = (mq.size.height - 40).clamp(320.0, double.infinity).toDouble();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.blue.withValues(alpha: 0.10), kDeskBackground, AppColors.mint.withValues(alpha: 0.12)],
        ),
      ),
      child: Center(
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.14), blurRadius: 48, offset: const Offset(0, 16))],
          ),
          clipBehavior: Clip.antiAlias,
          child: MediaQuery(
            data: mq.copyWith(size: Size(width, height), padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
            child: child,
          ),
        ),
      ),
    );
  }
}
