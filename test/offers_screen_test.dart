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
  bool empty = false;
  List<OfferCategory> offerCats = const [];
  @override
  Future<Paged<Offer>> offers({String? q, int? categoryId, int? businessId, int page = 1, int perPage = 20, CancelToken? cancelToken}) async {
    calls++;
    if (failWith != null) throw failWith!;
    if (empty) return const Paged(items: [], page: 1, lastPage: 1, total: 0);
    return Paged(items: [
      Offer.fromJson({'id': 25, 'title': 'Buy 2 Get one on 50% discount', 'image': null, 'business': {'id': 91, 'name': 'Ebas Cafe', 'category_label': 'Restaurants & Cafes'}}),
    ], page: 1, lastPage: 1, total: 1);
  }

  @override
  Future<Categories> categories() async => Categories(shop: const [], offer: offerCats);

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

  testWidgets('only categories that hold offers are shown as filters', (tester) async {
    final repo = _Repo()
      ..offerCats = [
        OfferCategory.fromJson({'id': 1, 'name': 'Sweets', 'offers': 3}),
        OfferCategory.fromJson({'id': 2, 'name': 'sweet box', 'offers': 0}),
        OfferCategory.fromJson({'id': 3, 'name': 'Essential', 'offers': 0}),
      ];
    await tester.pumpWidget(ProviderScope(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: const OffersScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Sweets'), findsOneWidget);
    expect(find.text('sweet box'), findsNothing);
    expect(find.text('Essential'), findsNothing);
  });

  test('a server without counts keeps every category (older backend)', () {
    expect(OfferCategory.fromJson({'id': 1, 'name': 'Food'}).hasOffers, isTrue);
    expect(OfferCategory.fromJson({'id': 1, 'name': 'Food', 'offers': 0}).hasOffers, isFalse);
  });

  testWidgets('no offers at all: illustrated empty state that points to Explore', (tester) async {
    final repo = _Repo()..empty = true;
    await tester.pumpWidget(ProviderScope(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: const OffersScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('No offers right now'), findsOneWidget);
    expect(find.text('Explore shops'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
