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
  const NavItem(this.icon, this.label, {this.badge = 0});
  final IconData icon;
  final String label;

  /// A count shown on the icon (new orders); nothing when zero.
  final int badge;
}

/// Docked bottom bar in the standard pattern: a flat surface with a hairline on
/// top, a small pill that slides in behind the active icon, and the label
/// underneath. Content still scrolls underneath (Scaffold.extendBody) so screens
/// keep their bottom padding.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({super.key, required this.index, required this.onTap, required this.items, this.dark = false});
  final int index;
  final ValueChanged<int> onTap;
  final List<NavItem> items;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF111827) : Colors.white;
    final inactive = dark ? Colors.white60 : AppColors.slate500;
    final active = dark ? Colors.white : AppColors.blueDeep;
    final activeBg = dark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFE4F2FD);
    // Grow with large accessibility fonts instead of clipping the labels.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final height = 64 + (textScale - 1).clamp(0.0, 1.0) * 26;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: dark ? Colors.white10 : AppColors.hairline)),
        boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: dark ? 0.22 : 0.05), blurRadius: 12, offset: const Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      label: items[i].badge > 0 ? '${items[i].label}, ${items[i].badge} new' : items[i].label,
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Haptics.select();
                          onTap(i);
                        },
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.center,
                                children: [
                                  // The pill grows in behind the active icon only; the label stays on the bar.
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOutCubic,
                                    width: i == index ? 56 : 30,
                                    height: 30,
                                    decoration: BoxDecoration(color: i == index ? activeBg : activeBg.withValues(alpha: 0), borderRadius: BorderRadius.circular(15)),
                                  ),
                                  Icon(items[i].icon, size: 22, color: i == index ? active : inactive),
                                  if (items[i].badge > 0)
                                    Positioned(
                                      right: 4,
                                      top: -3,
                                      child: Container(
                                        constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(color: AppColors.voucherRed, borderRadius: BorderRadius.circular(999), border: Border.all(color: bg, width: 1.5)),
                                        child: Text(items[i].badge > 99 ? '99+' : '${items[i].badge}', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.1)),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              // Shrinks to fit a narrow tab instead of cutting the word short.
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(items[i].label, maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: i == index ? FontWeight.w700 : FontWeight.w600, letterSpacing: 0.1, color: i == index ? active : inactive)),
                                ),
                              ),
                            ],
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