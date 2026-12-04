import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/credits.dart';
import '../../shared/models/loyalty.dart';
import '../../shared/models/shop_order.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';

MerchantRepository merchantRepo(Ref ref) {
  final r = ref.watch(merchantRepositoryProvider);
  if (r == null) throw StateError('Merchant context missing');
  return r;
}

final merchantDashboardProvider = FutureProvider<Map<String, dynamic>>((ref) => merchantRepo(ref).dashboard());
final merchantTransactionsProvider = FutureProvider<TransactionsPage>((ref) => merchantRepo(ref).transactions());
final merchantStaffProvider = FutureProvider<List<Map<String, dynamic>>>((ref) => merchantRepo(ref).staff());
final merchantStampTemplatesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) => merchantRepo(ref).stampCardTemplates());
final merchantVouchersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) => merchantRepo(ref).vouchers());
final merchantSettingsProvider = FutureProvider<Map<String, dynamic>>((ref) => merchantRepo(ref).settings());
final merchantProfileDetailsProvider = FutureProvider<Map<String, dynamic>>((ref) => merchantRepo(ref).profileDetails());
final merchantClaimablesProvider = FutureProvider.family<Claimables, int>((ref, customerId) => merchantRepo(ref).claimables(customerId));
final merchantCustomerStampsProvider = FutureProvider.family<List<CustomerStampCard>, int>((ref, customerId) => merchantRepo(ref).customerStampCards(customerId));
final merchantCustomerActivityProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, customerId) => merchantRepo(ref).recentActivity(customerId));
/// Sale field values a customer used before (their vehicle numbers). A failure just means no suggestions.
final merchantCustomerSaleFieldsProvider = FutureProvider.family<SaleFieldMemory, int>((ref, customerId) async {
  try {
    return await merchantRepo(ref).customerSaleFieldMemory(customerId);
  } catch (_) {
    return SaleFieldMemory.none;
  }
});
final merchantCustomerSummaryProvider = FutureProvider.family<CustomerSummary, int>((ref, customerId) => merchantRepo(ref).customerSummary(customerId));

/// The shop's SMS, email and WhatsApp credits (Shop > Message credits).
final merchantCreditsProvider = FutureProvider.autoDispose<MessageCredits>((ref) => merchantRepo(ref).credits());

/// How the shop takes online orders (the Orders tab's settings screen).
final merchantOrderSettingsProvider = FutureProvider.autoDispose<OrderSettings>((ref) => merchantRepo(ref).orderSettings());

/// Last customers served this session, for quick re-selection at the counter.
class RecentCustomers extends Notifier<List<PosCustomer>> {
  @override
  List<PosCustomer> build() => const [];
  void push(PosCustomer c) {
    state = [c, ...state.where((x) => x.id != c.id)].take(8).toList();
  }
}

final recentCustomersProvider = NotifierProvider<RecentCustomers, List<PosCustomer>>(RecentCustomers.new);

bool _registered = false;
void registerMerchantPrivateProviders() {
  if (_registered) return;
  _registered = true;
  privateDataProviders.addAll([
    merchantDashboardProvider,
    merchantTransactionsProvider,
    merchantStaffProvider,
    merchantStampTemplatesProvider,
    merchantVouchersProvider,
    merchantSettingsProvider,
    merchantProfileDetailsProvider,
    merchantCatalogProvider,
    merchantRewardsMenuProvider,
    merchantRewardRulesProvider,
    merchantCashbackTemplatesProvider,
    merchantProductsProvider,
    merchantProductCategoriesProvider,
    merchantClaimablesProvider,
    merchantCustomerStampsProvider,
    merchantCustomerActivityProvider,
    merchantCustomerSaleFieldsProvider,
    recentCustomersProvider,
  ]);
}

void refreshAfterSale(WidgetRef ref, int customerId) {
  ref.invalidate(merchantTransactionsProvider);
  ref.invalidate(merchantDashboardProvider);
  ref.invalidate(merchantClaimablesProvider(customerId));
  ref.invalidate(merchantCustomerStampsProvider(customerId));
  ref.invalidate(merchantCustomerActivityProvider(customerId));
  ref.invalidate(merchantCustomerSaleFieldsProvider(customerId));
  ref.invalidate(merchantCustomerSummaryProvider(customerId));
}

final merchantCatalogProvider = FutureProvider<Catalog>((ref) => merchantRepo(ref).catalog());
final merchantRewardsMenuProvider = FutureProvider<RewardsMenu>((ref) => merchantRepo(ref).rewardsMenu());
final merchantRewardRulesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => merchantRepo(ref).rewardRules());
final merchantCashbackTemplatesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => merchantRepo(ref).cashbackTemplates());
final merchantProductsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) => merchantRepo(ref).products());
final merchantProductCategoriesProvider = FutureProvider.autoDispose<ProductCategoryMenu>((ref) => merchantRepo(ref).productCategoryMenu());
