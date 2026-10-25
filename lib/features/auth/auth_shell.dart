import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Shared frame for sign-in and registration: brand gradient with soft wave
/// shapes behind a centred white card, a close/back control in the card's
/// corner, and the round "y" mark on top. Scrolls when the keyboard is up.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.child, required this.onLeading, this.leadingIcon = LucideIcons.x, this.maxWidth = 440});
  final Widget child;
  final VoidCallback onLeading;
  final IconData leadingIcon;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF49B9F6),
      body: Stack(fit: StackFit.expand, children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF53A6FA), Color(0xFF3CC7F0), Color(0xFF5EE8C8)]),
          ),
        ),
        const Positioned.fill(child: CustomPaint(painter: _WavesPainter())),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: const Color(0xFF0B3C5D).withValues(alpha: 0.18), blurRadius: 40, offset: const Offset(0, 18))],
                  ),
                  padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          icon: Icon(leadingIcon, size: 22, color: AppColors.slate700),
                          tooltip: leadingIcon == LucideIcons.x ? 'Close' : 'Back',
                          onPressed: onLeading,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        ),
                      ),
                      child,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// The round brand mark used at the top of auth cards.
class AuthMark extends StatelessWidget {
  const AuthMark({super.key, this.size = 108});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'YanoClub',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: AppColors.blue.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))]),
        child: ClipOval(child: Image.asset('assets/images/mark.png', fit: BoxFit.cover)),
      ),
    );
  }
}

/// "── OR ──" separator used between the primary action and alternative links.
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      const Expanded(child: Divider(color: AppColors.slate200, height: 1)),
      Padding(padding: const EdgeInsets.symmetric(horizontal: Space.md), child: Text('OR', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.slate400, letterSpacing: 1.2))),
      const Expanded(child: Divider(color: AppColors.slate200, height: 1)),
    ]);
  }
}

/// Blue text link with a leading icon, centred (sign in with email, register).
class AuthLink extends StatelessWidget {
  const AuthLink({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(foregroundColor: AppColors.blue, minimumSize: const Size(0, 44)),
      icon: Icon(icon, size: 20),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
    );
  }
}

class _WavesPainter extends CustomPainter {
  const _WavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.14);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Top-left lobe.
    final lobe = Path()
      ..moveTo(0, h * 0.30)
      ..cubicTo(w * 0.10, h * 0.05, w * 0.28, h * 0.08, w * 0.30, 0)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(lobe, fill);

    // Right sweep.
    final sweep = Path()
      ..moveTo(w, h * 0.10)
      ..cubicTo(w * 0.72, h * 0.25, w * 0.80, h * 0.55, w, h * 0.70)
      ..lineTo(w, h * 0.10)
      ..close();
    canvas.drawPath(sweep, fill);

    // Bottom-left bowl.
    final bowl = Path()
      ..moveTo(0, h * 0.62)
      ..cubicTo(w * 0.15, h * 0.52, w * 0.30, h * 0.60, w * 0.34, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(bowl, fill);

    // Thin guide curves.
    final c1 = Path()
      ..moveTo(0, h * 0.74)
      ..cubicTo(w * 0.12, h * 0.56, w * 0.26, h * 0.66, w * 0.36, h);
    canvas.drawPath(c1, line);
    final c2 = Path()
      ..moveTo(w * 0.70, 0)
      ..cubicTo(w * 0.80, h * 0.22, w * 0.98, h * 0.26, w, h * 0.30);
    canvas.drawPath(c2, line);
  }

  @override
  bool shouldRepaint(covariant _WavesPainter old) => false;
}
