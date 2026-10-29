import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

/// Shared frame for sign-in and registration: light grey page behind a
/// centred white card, a close/back control in the card's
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
      backgroundColor: const Color(0xFFF3F5F8),
      body: Stack(fit: StackFit.expand, children: [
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
                    border: Border.all(color: AppColors.hairline),
                    boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.06), blurRadius: 24, offset: const Offset(0, 8))],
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
