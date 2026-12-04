import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/desktop.dart';
import '../core/widgets/transitions.dart';
import '../features/auth/auth_flow.dart';
import '../features/auth/business_register_screen.dart';
import '../features/auth/session_controller.dart';
import '../features/customer/balances_screen.dart';
import '../features/customer/customer_screens.dart';
import '../features/customer/my_orders_screen.dart';
import '../features/discovery/directory_listing_screen.dart';
import '../features/discovery/discovery_screens.dart';
import '../features/discovery/shop_detail_screen.dart';
import '../features/merchant/activity_log_screen.dart';
import '../features/merchant/credits_screen.dart';
import '../features/merchant/merchant_screens.dart';
import '../features/profile/profile_screen.dart';
import '../features/shell/customer_shell.dart';
import '../features/vouchers/voucher_screens.dart';

/// Rebuilds redirects when the session changes without resetting navigation.
class _SessionListenable extends ChangeNotifier {
  _SessionListenable(Ref ref) {
    ref.listen(sessionProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionListenable(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      if (session.isLoading) return null; // splash shows until restore completes
      final user = session.value;
      final loc = state.matchedLocation;

      final isMerchantRoute = loc.startsWith('/merchant');
      final isPrivateCustomerRoute = loc.startsWith('/me/');

      if (isMerchantRoute && (user == null || !user.isMerchant)) return '/';
      if (isPrivateCustomerRoute && user == null) return '/auth';
      if (loc == '/auth' && user != null) return user.isMerchant ? '/merchant' : '/';
      return null;
    },
    routes: [
      GoRoute(path: '/auth', pageBuilder: (c, s) => const MaterialPage(fullscreenDialog: true, child: AuthScreen())),
      GoRoute(path: '/auth/register-business', pageBuilder: (c, s) => const MaterialPage(fullscreenDialog: true, child: BusinessRegisterScreen())),

      // ── Customer / guest ───────────────────────────────────────────────
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => CustomerShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/', builder: (c, s) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/explore', builder: (c, s) => ExploreScreen(initialCategory: s.uri.queryParameters['category'], initialQuery: s.uri.queryParameters['q']))]),
          StatefulShellBranch(routes: [GoRoute(path: '/offers', builder: (c, s) => const OffersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/rewards', builder: (c, s) => const RewardsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (c, s) => const ProfileScreen())]),
        ],
      ),
      GoRoute(path: '/shops/:id', pageBuilder: (c, s) => appPage(s, ShopDetailScreen(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0))),
      GoRoute(path: '/directory/:id', pageBuilder: (c, s) => appPage(s, DirectoryListingScreen(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0))),
      GoRoute(path: '/offers/:id', pageBuilder: (c, s) => appPage(s, OfferDetailScreen(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0))),
      GoRoute(path: '/search', pageBuilder: (c, s) => const MaterialPage(fullscreenDialog: true, child: SearchScreen())),
      GoRoute(path: '/me/qr', pageBuilder: (c, s) => appPage(s, const MyQrScreen())),
      GoRoute(path: '/me/points', pageBuilder: (c, s) => appPage(s, const BalancesScreen(kind: BalanceKind.points))),
      GoRoute(path: '/me/cashback', pageBuilder: (c, s) => appPage(s, const BalancesScreen(kind: BalanceKind.cashback))),
      GoRoute(path: '/me/activity', pageBuilder: (c, s) => appPage(s, const ActivityScreen())),
      GoRoute(path: '/me/stamps', pageBuilder: (c, s) => appPage(s, const StampCardsScreen())),
      GoRoute(path: '/me/vouchers', pageBuilder: (c, s) => appPage(s, const VouchersScreen())),
      GoRoute(path: '/me/vouchers/:id', pageBuilder: (c, s) => appPage(s, VoucherDetailScreen(assignmentId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0))),
      GoRoute(path: '/me/shops/:id', pageBuilder: (c, s) => appPage(s, MembershipScreen(businessId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0))),
      GoRoute(path: '/me/edit', pageBuilder: (c, s) => appPage(s, const EditProfileScreen())),
      GoRoute(path: '/me/orders', pageBuilder: (c, s) => appPage(s, const MyOrdersScreen())),

      // ── Merchant POS ───────────────────────────────────────────────────
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MerchantShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/merchant', builder: (c, s) => const PosHomeScreen())]),
          // Keep in step with MerchantShell.ordersTab.
          StatefulShellBranch(routes: [GoRoute(path: '/merchant/orders', builder: (c, s) => const MerchantOrdersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/merchant/customers', builder: (c, s) => const MerchantCustomersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/merchant/rewards', builder: (c, s) => const MerchantRewardsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/merchant/transactions', builder: (c, s) => const MerchantTransactionsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/merchant/shop', builder: (c, s) => const MerchantShopScreen())]),
        ],
      ),
      GoRoute(path: '/merchant/sale', pageBuilder: (c, s) => MaterialPage(fullscreenDialog: true, child: DesktopCentered(child: NewSaleScreen(customerId: int.tryParse(s.uri.queryParameters['customer'] ?? ''))))),
      GoRoute(path: '/merchant/scan', pageBuilder: (c, s) => const MaterialPage(fullscreenDialog: true, child: DesktopCentered(child: ScanScreen()))),
      GoRoute(path: '/merchant/customers/:id', pageBuilder: (c, s) => appPage(s, MerchantCustomerDetailScreen(customerId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0))),
      GoRoute(path: '/merchant/rewards/new-stamp-card', pageBuilder: (c, s) => appPage(s, const CreateStampCardScreen())),
      GoRoute(path: '/merchant/products', pageBuilder: (c, s) => appPage(s, const ProductsScreen())),
      GoRoute(path: '/merchant/orders/settings', pageBuilder: (c, s) => appPage(s, const OrderSettingsScreen())),
      GoRoute(path: '/merchant/settings/profile', pageBuilder: (c, s) => appPage(s, const ProfileSettingsScreen())),
      GoRoute(path: '/merchant/settings/system', pageBuilder: (c, s) => appPage(s, const SystemSettingsScreen())),
      GoRoute(path: '/merchant/activity', pageBuilder: (c, s) => appPage(s, const ActivityLogScreen())),
      GoRoute(path: '/merchant/credits', pageBuilder: (c, s) => appPage(s, const CreditsScreen())),
      GoRoute(path: '/merchant/rewards/new-voucher', pageBuilder: (c, s) => appPage(s, CreateVoucherScreen(scratch: s.uri.queryParameters['type'] == 'scratch'))),
    ],
  );
});
