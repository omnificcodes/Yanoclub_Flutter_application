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
      body: shell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: AppColors.slate100)),
          boxShadow: [BoxShadow(color: AppColors.slate900.withValues(alpha: 0.04), blurRadius: 16, offset: const Offset(0, -4))],
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) {
            Haptics.select();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          destinations: const [
            NavigationDestination(icon: Icon(LucideIcons.house), selectedIcon: Icon(LucideIcons.house), label: 'Home'),
            NavigationDestination(icon: Icon(LucideIcons.compass), label: 'Explore'),
            NavigationDestination(icon: Icon(LucideIcons.badgePercent), label: 'Offers'),
            NavigationDestination(icon: Icon(LucideIcons.gift), label: 'Rewards'),
            NavigationDestination(icon: Icon(LucideIcons.circleUser), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}
