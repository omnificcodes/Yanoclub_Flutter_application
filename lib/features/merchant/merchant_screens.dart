/// Merchant POS experience. One import for the router.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../push/push_providers.dart';
import '../shell/customer_shell.dart';
import 'merchant_providers.dart';
import 'order_alerts.dart';

export 'customers_screens.dart';
export 'order_settings_screen.dart';
export 'orders_screen.dart';
export 'pos_home_screen.dart';
export 'products_screen.dart';
export 'rewards_screens.dart';
export 'sale_screen.dart';
export 'scan_screen.dart';
export 'settings_screens.dart';
export 'shop_screen.dart';
export 'transactions_screen.dart';

class MerchantShell extends ConsumerStatefulWidget {
  const MerchantShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  /// Position of the Orders tab in the bar (and its branch in the router).
  static const ordersTab = 1;

  @override
  ConsumerState<MerchantShell> createState() => _MerchantShellState();
}

class _MerchantShellState extends ConsumerState<MerchantShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// No polling while the app is in the background; an immediate check when it returns.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(orderPulseProvider.notifier).setPaused(state != AppLifecycleState.resumed);
  }

  @override
  Widget build(BuildContext context) {
    registerMerchantPrivateProviders();
    final shell = widget.shell;
    // Watching keeps the new-order check running on every merchant tab.
    final pending = ref.watch(orderPulseProvider.select((s) => s.pending));
    // A new-order push while the app is open: check now instead of waiting for the next tick.
    ref.listen(pushForegroundProvider, (_, next) {
      if (next.value?.isNewOrder ?? false) ref.read(orderPulseProvider.notifier).check();
    });

    return Scaffold(
      body: Stack(
        children: [
          shell,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: NewOrderBanner(onOpen: () => shell.goBranch(MerchantShell.ordersTab, initialLocation: true)),
          ),
        ],
      ),
      extendBody: true,
      bottomNavigationBar: FloatingNavBar(
        dark: true,
        index: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: [
          const NavItem(LucideIcons.layoutGrid, 'POS'),
          NavItem(LucideIcons.shoppingBag, 'Orders', badge: pending),
          const NavItem(LucideIcons.users, 'Customers'),
          const NavItem(LucideIcons.gift, 'Rewards'),
          const NavItem(LucideIcons.receipt, 'Sales'),
          const NavItem(LucideIcons.store, 'Shop'),
        ],
      ),
    );
  }
}
