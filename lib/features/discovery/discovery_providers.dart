import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/shop.dart';
import '../../shared/repositories/discovery_repository.dart';
import '../auth/session_controller.dart';
import 'location_controller.dart';

final categoriesProvider = FutureProvider<Categories>((ref) => ref.watch(discoveryRepositoryProvider).categories());

/// Home: first page of nearby shops for the current point (or newest without one).
final nearbyShopsProvider = FutureProvider.autoDispose<Paged<Shop>>((ref) {
  // Only the coordinates matter here; permission bookkeeping must not refetch.
  final loc = ref.watch(locationProvider.select((l) => (latitude: l.latitude, longitude: l.longitude, hasPoint: l.hasPoint)));
  final repo = ref.watch(discoveryRepositoryProvider);
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 3), link.close);
  ref.onDispose(timer.cancel);
  return repo.shops(ShopQuery(lat: loc.latitude, lng: loc.longitude, perPage: 12, sort: loc.hasPoint ? 'distance' : 'newest'));
});

/// Home: registered merchants for the "Our partners" row.
final partnersProvider = FutureProvider.autoDispose<List<Shop>>((ref) {
  final loc = ref.watch(locationProvider.select((l) => (latitude: l.latitude, longitude: l.longitude)));
  final repo = ref.watch(discoveryRepositoryProvider);
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 3), link.close);
  ref.onDispose(timer.cancel);
  return repo.partners(lat: loc.latitude, lng: loc.longitude);
});

/// Home: admin promo banners. Cached a few minutes like the other home data.
final homeBannersProvider = FutureProvider.autoDispose<List<AdBanner>>((ref) {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 5), link.close);
  ref.onDispose(timer.cancel);
  return ref.watch(discoveryRepositoryProvider).banners();
});

final featuredOffersProvider = FutureProvider.autoDispose<Paged<Offer>>((ref) {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 3), link.close);
  ref.onDispose(timer.cancel);
  return ref.watch(discoveryRepositoryProvider).offers(perPage: 10);
});

final shopDetailProvider = FutureProvider.autoDispose.family<ShopDetail, int>((ref, id) {
  final loc = ref.watch(locationProvider.select((l) => (latitude: l.latitude, longitude: l.longitude)));
  return ref.watch(discoveryRepositoryProvider).shop(id, lat: loc.latitude, lng: loc.longitude);
});

final offerDetailProvider = FutureProvider.autoDispose.family<Offer, int>((ref, id) => ref.watch(discoveryRepositoryProvider).offer(id));

/// OpenStreetMap directory listing (a business not on YanoClub yet).
final directoryListingProvider = FutureProvider.autoDispose.family<({Shop listing, int? redirectToShopId}), int>((ref, id) {
  final loc = ref.watch(locationProvider.select((l) => (latitude: l.latitude, longitude: l.longitude)));
  return ref.watch(discoveryRepositoryProvider).directoryListing(id, lat: loc.latitude, lng: loc.longitude);
});

// ── Paginated, filterable shop list (Explore + Search) ──────────────────────

class ShopListState {
  const ShopListState({this.query = const ShopQuery(), this.items = const [], this.page = 1, this.lastPage = 1, this.total = 0, this.loading = false, this.loadingMore = false, this.error});
  final ShopQuery query;
  final List<Shop> items;
  final int page;
  final int lastPage;
  final int total;
  final bool loading;
  final bool loadingMore;
  final Object? error;

  bool get hasMore => page < lastPage;
  bool get isEmpty => !loading && error == null && items.isEmpty;

  ShopListState copyWith({ShopQuery? query, List<Shop>? items, int? page, int? lastPage, int? total, bool? loading, bool? loadingMore, Object? error, bool clearError = false}) =>
      ShopListState(
        query: query ?? this.query,
        items: items ?? this.items,
        page: page ?? this.page,
        lastPage: lastPage ?? this.lastPage,
        total: total ?? this.total,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        error: clearError ? null : (error ?? this.error),
      );
}

class ShopListController extends Notifier<ShopListState> {
  CancelToken? _cancel;
  int _generation = 0;

  @override
  ShopListState build() {
    ref.onDispose(() => _cancel?.cancel());
    // Follow the location: a new point re-sorts the list.
    ref.listen(locationProvider, (prev, next) {
      if (prev?.latitude != next.latitude || prev?.longitude != next.longitude) {
        setQuery(state.query.copyWith(lat: next.latitude, lng: next.longitude, clearLocation: !next.hasPoint, sort: next.hasPoint ? 'distance' : 'newest'));
      }
    });
    final loc = ref.read(locationProvider);
    final initial = ShopQuery(lat: loc.latitude, lng: loc.longitude, sort: loc.hasPoint ? 'distance' : 'newest');
    Future.microtask(() => load(initial));
    return ShopListState(query: initial, loading: true);
  }

  Future<void> setQuery(ShopQuery q) => load(q);

  Future<void> search(String q) => load(state.query.copyWith(q: q, page: 1));

  Future<void> setCategory(String? slug) => load(state.query.copyWith(category: slug, clearCategory: slug == null, page: 1));

  Future<void> setSort(String sort) => load(state.query.copyWith(sort: sort, page: 1));

  Future<void> refresh() => load(state.query.copyWith(page: 1));

  Future<void> load(ShopQuery q) async {
    _cancel?.cancel();
    final token = _cancel = CancelToken();
    final gen = ++_generation;
    // A new generation supersedes any page-N fetch in flight: drop its flag too,
    // or loadMore() stays blocked for the rest of the session.
    state = state.copyWith(query: q.copyWith(page: 1), loading: true, loadingMore: false, clearError: true);
    try {
      final r = await ref.read(discoveryRepositoryProvider).shops(q.copyWith(page: 1), cancelToken: token);
      if (gen != _generation) return;
      state = state.copyWith(items: r.items, page: r.page, lastPage: r.lastPage, total: r.total, loading: false);
    } catch (e) {
      if (gen != _generation || token.isCancelled) return;
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (state.loadingMore || state.loading || !state.hasMore) return;
    final gen = _generation;
    state = state.copyWith(loadingMore: true);
    try {
      final r = await ref.read(discoveryRepositoryProvider).shops(state.query.copyWith(page: state.page + 1));
      if (gen != _generation) return;
      state = state.copyWith(items: [...state.items, ...r.items], page: r.page, lastPage: r.lastPage, total: r.total, loadingMore: false);
    } catch (_) {
      if (gen == _generation) state = state.copyWith(loadingMore: false);
    }
  }
}

final shopListProvider = NotifierProvider<ShopListController, ShopListState>(ShopListController.new);

// ── Offers list ─────────────────────────────────────────────────────────────

class OfferListState {
  const OfferListState({this.q, this.categoryId, this.items = const [], this.page = 1, this.lastPage = 1, this.loading = false, this.loadingMore = false, this.error});
  final String? q;
  final int? categoryId;
  final List<Offer> items;
  final int page;
  final int lastPage;
  final bool loading;
  final bool loadingMore;
  final Object? error;
  bool get hasMore => page < lastPage;

  OfferListState copyWith({String? q, int? categoryId, bool clearCategory = false, List<Offer>? items, int? page, int? lastPage, bool? loading, bool? loadingMore, Object? error, bool clearError = false}) =>
      OfferListState(
        q: q ?? this.q,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        items: items ?? this.items,
        page: page ?? this.page,
        lastPage: lastPage ?? this.lastPage,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        error: clearError ? null : (error ?? this.error),
      );
}

class OfferListController extends Notifier<OfferListState> {
  CancelToken? _cancel;
  int _gen = 0;

  @override
  OfferListState build() {
    ref.onDispose(() => _cancel?.cancel());
    Future.microtask(load);
    return const OfferListState(loading: true);
  }

  Future<void> search(String q) {
    state = state.copyWith(q: q);
    return load();
  }

  Future<void> setCategory(int? id) {
    state = state.copyWith(categoryId: id, clearCategory: id == null);
    return load();
  }

  Future<void> load() async {
    _cancel?.cancel();
    final token = _cancel = CancelToken();
    final gen = ++_gen;
    state = state.copyWith(loading: true, loadingMore: false, clearError: true);
    try {
      final r = await ref.read(discoveryRepositoryProvider).offers(q: state.q, categoryId: state.categoryId, cancelToken: token);
      if (gen != _gen) return;
      state = state.copyWith(items: r.items, page: r.page, lastPage: r.lastPage, loading: false);
    } catch (e) {
      if (gen != _gen || token.isCancelled) return;
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (state.loadingMore || state.loading || !state.hasMore) return;
    final gen = _gen;
    state = state.copyWith(loadingMore: true);
    try {
      final r = await ref.read(discoveryRepositoryProvider).offers(q: state.q, categoryId: state.categoryId, page: state.page + 1);
      if (gen != _gen) return;
      state = state.copyWith(items: [...state.items, ...r.items], page: r.page, lastPage: r.lastPage, loadingMore: false);
    } catch (_) {
      if (gen == _gen) state = state.copyWith(loadingMore: false);
    }
  }
}

final offerListProvider = NotifierProvider<OfferListController, OfferListState>(OfferListController.new);
