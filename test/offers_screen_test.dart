import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_screens.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';
import 'package:yanoclub_flutter/shared/repositories/discovery_repository.dart';

/// The Offers tab wired to the real controller and a scripted repository:
/// proves the tab shows server offers, not the empty state, once data lands.
class _Repo implements DiscoveryRepository {
  Object? failWith;
  int calls = 0;
  @override
  Future<Paged<Offer>> offers({String? q, int? categoryId, int? businessId, int page = 1, int perPage = 20, CancelToken? cancelToken}) async {
    calls++;
    if (failWith != null) throw failWith!;
    return Paged(items: [
      Offer.fromJson({'id': 25, 'title': 'Buy 2 Get one on 50% discount', 'image': null, 'business': {'id': 91, 'name': 'Ebas Cafe', 'category_label': 'Restaurants & Cafes'}}),
    ], page: 1, lastPage: 1, total: 1);
  }

  @override
  Future<Categories> categories() async => const Categories(shop: [], offer: []);

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}

void main() {
  testWidgets('Offers tab renders server offers (industry artwork when no photo)', (tester) async {
    final repo = _Repo();
    await tester.pumpWidget(ProviderScope(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: const OffersScreen()),
    ));
    await tester.pump(); // build + microtask load
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(repo.calls, 1);
    expect(find.text('No offers right now'), findsNothing);
    expect(find.text('Buy 2 Get one on 50% discount'), findsOneWidget);
    expect(find.text('EC'), findsWidgets); // logo initials: artwork centre and the shop badge
  });

  testWidgets('Offers tab shows the error state with retry when the request fails', (tester) async {
    final repo = _Repo()..failWith = Exception('down');
    await tester.pumpWidget(ProviderScope(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: const OffersScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('No offers right now'), findsNothing);
    expect(find.text('Something went wrong'), findsOneWidget);
  });
}
