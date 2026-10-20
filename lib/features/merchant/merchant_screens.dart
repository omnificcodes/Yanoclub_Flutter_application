/// Merchant POS experience. One import for the router.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';
import 'merchant_providers.dart';

export 'customers_screens.dart';
export 'pos_home_screen.dart';
export 'rewards_screens.dart';
export 'sale_screen.dart';
export 'scan_screen.dart';
export 'shop_screen.dart';
export 'transactions_screen.dart';

class MerchantShell extends ConsumerWidget {
  const MerchantShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerMerchantPrivateProviders();
    return Scaffold(
      body: shell,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: AppColors.slate100))),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) {
            Haptics.select();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          destinations: const [
            NavigationDestination(icon: Icon(LucideIcons.layoutGrid), label: 'POS'),
            NavigationDestination(icon: Icon(LucideIcons.users), label: 'Customers'),
            NavigationDestination(icon: Icon(LucideIcons.gift), label: 'Rewards'),
            NavigationDestination(icon: Icon(LucideIcons.receipt), label: 'Sales'),
            NavigationDestination(icon: Icon(LucideIcons.store), label: 'Shop'),
          ],
        ),
      ),
    );
  }
}
