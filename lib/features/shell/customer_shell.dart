import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';

/// Five-tab customer navigation. Every tab is open to guests.
class CustomerShell extends StatelessWidget {
  const CustomerShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: FloatingNavBar(
        index: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          NavItem(LucideIcons.house, 'Home'),
          NavItem(LucideIcons.compass, 'Explore'),
          NavItem(LucideIcons.badgePercent, 'Offers'),
          NavItem(LucideIcons.gift, 'Rewards'),
          NavItem(LucideIcons.circleUser, 'Profile'),
        ],
      ),
    );
  }
}

class NavItem {
  const NavItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// Floating frosted pill. Content scrolls underneath (Scaffold.extendBody).
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({super.key, required this.index, required this.onTap, required this.items, this.dark = false});
  final int index;
  final ValueChanged<int> onTap;
  final List<NavItem> items;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xF0111827) : Colors.white.withValues(alpha: 0.86);
    final inactive = dark ? Colors.white54 : AppColors.slate400;
    // Grow with large accessibility fonts instead of clipping the labels.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final height = 72 + (textScale - 1).clamp(0.0, 1.0) * 26;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: dark ? Colors.white10 : Colors.white),
              boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.12), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      label: items[i].label,
                      excludeSemantics: true, // the visible label is already the name; avoid "Home Home"
                      child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Haptics.select();
                        onTap(i);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        decoration: BoxDecoration(
                          color: i == index ? (dark ? Colors.white.withValues(alpha: 0.10) : AppColors.blue.withValues(alpha: 0.10)) : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(items[i].icon, size: 20, color: i == index ? (dark ? Colors.white : AppColors.blueDeep) : inactive),
                            const SizedBox(height: 3),
                            Text(items[i].label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.2, color: i == index ? (dark ? Colors.white : AppColors.blueDeep) : inactive)),
                          ],
                        ),
                      ),
                    ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
