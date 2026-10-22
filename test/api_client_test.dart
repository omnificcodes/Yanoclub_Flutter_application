import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/security/token_storage.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

/// In-memory stand-in for the keystore.
class FakeTokens extends TokenStorage {
  FakeTokens(this._token);
  String? _token;
  @override
  Future<String?> read() async => _token;
  @override
  Future<void> write(String token) async => _token = token;
  @override
  Future<void> clear() async => _token = null;
}

/// Scripted HTTP adapter: path → (status, body). Records every request.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.routes);
  final Map<String, (int, Object)> routes;
  final List<RequestOptions> requests = [];
  int failNetworkTimes = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    if (failNetworkTimes > 0) {
      failNetworkTimes--;
      throw DioException.connectionTimeout(timeout: const Duration(seconds: 1), requestOptions: options);
    }
    final r = routes[options.path] ?? (404, {'status': false, 'message': 'nope'});
    final body = r.$2 is String ? r.$2 as String : _json(r.$2);
    final html = body.trimLeft().startsWith('<');
    return ResponseBody.fromString(body, r.$1, headers: {'content-type': [html ? 'text/html' : 'application/json']});
  }

  static String _json(Object o) => const JsonEncoderShim().encode(o);

  @override
  void close({bool force = false}) {}
}

class JsonEncoderShim {
  const JsonEncoderShim();
  String encode(Object o) => _enc(o);
  String _enc(Object? o) {
    if (o == null) return 'null';
    if (o is num || o is bool) return '$o';
    if (o is String) return '"${o.replaceAll('"', '\\"')}"';
    if (o is List) return '[${o.map(_enc).join(',')}]';
    if (o is Map) return '{${o.entries.map((e) => '"${e.key}":${_enc(e.value)}').join(',')}}';
    return '"$o"';
  }
}

void main() {
  late FakeAdapter adapter;
  late ApiClient client;
  int unauthorizedCalls = 0;

  setUp(() {
    unauthorizedCalls = 0;
    adapter = FakeAdapter({
      '/public/shops': (200, {'status': true, 'data': [], 'meta': {'current_page': 1, 'last_page': 1, 'total': 0}}),
      '/mobile/me': (401, {'message': 'Unauthenticated.'}),
      '/store-purchase': (200, {'status': true, 'message': 'Purchase recorded', 'purchase_id': 618, 'points_earned': 800, 'data': {'id': 618, 'purchased_amount': 1500}}),
      '/claim-points': (400, {'status': false, 'message': 'Not enough valid (non-expired) points to claim.'}),
      '/auth/otp/send': (422, {'message': 'The phone field is required.', 'errors': {'phone': ['The phone field is required.']}}),
      '/auth/otp/verify': (429, {'status': false, 'message': 'Please wait 20 seconds before requesting another code.', 'retry_after': 20}),
      '/get-customers': (200, {'status': 'success', 'message': 'Phone search result', 'customer': null}),
      '/public/offers': (200, '<!doctype html><html><body>Maintenance</body></html>'),
    });
    client = ApiClient(FakeTokens('tok-123'), onUnauthorized: () => unauthorizedCalls++);
    client.dio.httpClientAdapter = adapter;
  });

  test('attaches the bearer token to authenticated requests only', () async {
    await client.get('/public/shops', noAuth: true);
    expect(adapter.requests.last.headers.containsKey('Authorization'), isFalse);
    await client.post('/store-purchase', data: {'key': 'K'});
    expect(adapter.requests.last.headers['Authorization'], 'Bearer tok-123');
  });

  test('401 on a private call notifies the session once', () async {
    await expectLater(client.get('/mobile/me'), throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'unauthorized', isTrue)));
    expect(unauthorizedCalls, 1);
  });

  test('Laravel status:false inside a 200/400 becomes a readable error', () async {
    await expectLater(client.post('/claim-points'), throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('Not enough valid'))));
  });

  test('validation errors are exposed per field', () async {
    try {
      await client.post('/auth/otp/send', noAuth: true);
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.isValidation, isTrue);
      expect(e.firstFieldError('phone'), contains('required'));
    }
  });

  test('rate limit carries retry_after', () async {
    try {
      await client.post('/auth/otp/verify', noAuth: true);
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.isRateLimited, isTrue);
      expect(e.retryAfter, 20);
    }
  });

  test('network failure is flagged so writes are treated as unknown, not failed', () async {
    adapter.failNetworkTimes = 1;
    try {
      await client.post('/store-purchase');
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.isNetwork, isTrue);
      expect(e.statusCode, isNull);
    }
  });

  test('a 200 that is not JSON is an error, never "success with no data"', () async {
    await expectLater(client.get('/public/offers', noAuth: true), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', isFalse).having((e) => e.message, 'message', contains('Unexpected'))));
  });

  test('"success"/"info" string statuses are treated as ok', () async {
    final r = await client.get('/get-customers', query: {'key': 'K', 'phone': '1234567'});
    expect(r['customer'], isNull);
  });

  group('MerchantRepository.recordSale', () {
    test('sends the same idempotency key on retry and reads server points', () async {
      final repo = MerchantRepository(client, 'KEY1');
      adapter.failNetworkTimes = 1;
      const key = '11111111-2222-4333-8444-555555555555';
      await expectLater(repo.recordSale(customerId: 1, amount: 1500, idempotencyKey: key), throwsA(isA<ApiException>()));
      final r = await repo.recordSale(customerId: 1, amount: 1500, idempotencyKey: key);
      expect(r.pointsEarned, 800);
      expect(r.purchaseId, 618);
      final sent = adapter.requests.where((q) => q.path == '/store-purchase').toList();
      expect(sent.length, 2);
      for (final q in sent) {
        expect((q.data as Map)['idempotency_key'], key);
        expect((q.data as Map)['key'], 'KEY1');
      }
    });

    test('duplicate response is surfaced, never counted as a new sale', () async {
      adapter.routes['/store-purchase'] = (200, {'status': true, 'duplicate': true, 'message': 'Purchase already processed.', 'purchase_id': 618, 'points_earned': 800, 'data': {'id': 618}});
      final r = await MerchantRepository(client, 'KEY1').recordSale(customerId: 1, amount: 1500, idempotencyKey: 'k');
      expect(r.duplicate, isTrue);
      expect(r.pointsEarned, 800);
    });
  });
}
