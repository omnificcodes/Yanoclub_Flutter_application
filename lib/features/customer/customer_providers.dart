import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/loyalty.dart';
import '../../shared/models/shop_order.dart';
import '../../shared/repositories/customer_repository.dart';
import '../auth/session_controller.dart';

/// All of these hold private data: registered in [privateDataProviders] so a
/// sign-out / account switch wipes them.
final customerHomeProvider = FutureProvider<CustomerHome>((ref) => ref.watch(customerRepositoryProvider).home());
final customerQrProvider = FutureProvider<CustomerQr>((ref) => ref.watch(customerRepositoryProvider).qr());
final customerActivityProvider = FutureProvider<List<ActivityItem>>((ref) => ref.watch(customerRepositoryProvider).activity(limit: 80));
final customerStampCardsProvider = FutureProvider<List<CustomerStampCard>>((ref) => ref.watch(customerRepositoryProvider).stampCards());
final customerVouchersProvider = FutureProvider<List<VoucherAssignment>>((ref) => ref.watch(customerRepositoryProvider).vouchers());
final membershipProvider = FutureProvider.family<MembershipDetail, int>((ref, businessId) => ref.watch(customerRepositoryProvider).membership(businessId));
final customerProfileProvider = FutureProvider<Map<String, dynamic>>((ref) => ref.watch(customerRepositoryProvider).profile());
final customerOrdersProvider = FutureProvider<List<CustomerOrder>>((ref) => ref.watch(customerRepositoryProvider).orders());

bool _registered = false;
void registerCustomerPrivateProviders() {
  if (_registered) return;
  _registered = true;
  privateDataProviders.addAll([
    customerHomeProvider,
    customerQrProvider,
    customerActivityProvider,
    customerStampCardsProvider,
    customerVouchersProvider,
    membershipProvider,
    customerProfileProvider,
    customerOrdersProvider,
  ]);
}

void refreshCustomerData(WidgetRef ref) {
  ref.invalidate(customerHomeProvider);
  ref.invalidate(customerActivityProvider);
  ref.invalidate(customerStampCardsProvider);
  ref.invalidate(customerVouchersProvider);
  ref.invalidate(membershipProvider);
}
