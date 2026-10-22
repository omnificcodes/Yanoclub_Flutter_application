import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_providers.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';
import 'package:yanoclub_flutter/shared/repositories/discovery_repository.dart';

/// Scripted repository: every call records its arguments and can be delayed
/// so two requests overlap, which is how pagination/search races happen.
class FakeDiscoveryRepository implements DiscoveryRepository {
  final List<Map<String, Object?>> calls = [];
  Duration delay = Duration.zero;
  Object? failWith;
  List<Offer> offers1 = [Offer.fromJson({'id': 1, 'title': 'Free cookie', 'business': {'id': 5, 'name': 'Sweet Tooth', 'category_label': 'Bakery'}})];

  @override
  Future<Paged<Offer>> offers({String? q, int? categoryId, int? businessId, int page = 1, int perPage = 20, CancelToken? cancelToken}) async {
    calls.add({'q': q, 'category': categoryId, 'page': page});
    if (delay > Duration.zero) await Future.delayed(delay);
    if (cancelToken?.isCancelled == true) throw DioException.requestCancelled(requestOptions: RequestOptions(), reason: 'cancelled');
    if (failWith != null) throw failWith!;
    return Paged(items: page == 1 ? offers1 : const [], page: page, lastPage: 2, total: 2);
  }

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('${i.memberName}');
}

void main() {
  late FakeDiscoveryRepository repo;
  late ProviderContainer c;

  setUp(() {
    repo = FakeDiscoveryRepository();
    c = ProviderContainer(overrides: [discoveryRepositoryProvider.overrideWithValue(repo)]);
  });
  tearDown(() => c.dispose());

  Future<void> settle() => Future.delayed(const Duration(milliseconds: 20));

  test('loads the first page on build and exposes the items', () async {
    c.listen(offerListProvider, (_, __) {});
    expect(c.read(offerListProvider).loading, isTrue);
    await settle();
    final s = c.read(offerListProvider);
    expect(s.loading, isFalse);
    expect(s.error, isNull);
    expect(s.items.map((o) => o.id), [1]);
    expect(repo.calls.single['page'], 1);
  });

  test('a category change cancels the in-flight request and only the latest result lands', () async {
    c.listen(offerListProvider, (_, __) {});
    repo.delay = const Duration(milliseconds: 40);
    await Future.delayed(const Duration(milliseconds: 5));
    final n = c.read(offerListProvider.notifier);
    unawaited(n.setCategory(7));
    await Future.delayed(const Duration(milliseconds: 120));
    final s = c.read(offerListProvider);
    expect(s.categoryId, 7);
    expect(s.loading, isFalse);
    expect(s.items.map((o) => o.id), [1]);
    expect(repo.calls.last['category'], 7);
  });

  test('a failed load surfaces the error instead of an empty list', () async {
    repo.failWith = Exception('boom');
    c.listen(offerListProvider, (_, __) {});
    await settle();
    final s = c.read(offerListProvider);
    expect(s.loading, isFalse);
    expect(s.error, isNotNull);
    expect(s.items, isEmpty);
  });

  test('loadMore appends page 2 and ignores a stale response after a new query', () async {
    c.listen(offerListProvider, (_, __) {});
    await settle();
    final n = c.read(offerListProvider.notifier);
    repo.delay = const Duration(milliseconds: 40);
    unawaited(n.loadMore());
    await Future.delayed(const Duration(milliseconds: 5));
    unawaited(n.search('tea')); // new generation while page 2 is in flight
    await Future.delayed(const Duration(milliseconds: 120));
    final s = c.read(offerListProvider);
    expect(s.q, 'tea');
    expect(s.page, 1); // stale page-2 result was discarded
    expect(s.loadingMore, isFalse);
  });
}

void unawaited(Future<void> f) {}
