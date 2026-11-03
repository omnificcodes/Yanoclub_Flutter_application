/// Merchant POS experience. One import for the router.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../shell/customer_shell.dart';
import 'merchant_providers.dart';

export 'customers_screens.dart';
export 'pos_home_screen.dart';
export 'products_screen.dart';
export 'rewards_screens.dart';
export 'sale_screen.dart';
export 'scan_screen.dart';
export 'settings_screens.dart';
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
      extendBody: true,
      bottomNavigationBar: FloatingNavBar(
        dark: true,
        index: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          NavItem(LucideIcons.layoutGrid, 'POS'),
          NavItem(LucideIcons.users, 'Customers'),
          NavItem(LucideIcons.gift, 'Rewards'),
          NavItem(LucideIcons.receipt, 'Sales'),
          NavItem(LucideIcons.store, 'Shop'),
        ],
      ),
    );
  }
}
