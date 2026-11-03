import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

class _Reply extends Interceptor {
  _Reply(this.body);
  final Map<String, dynamic> body;
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) =>
      handler.resolve(Response(requestOptions: options, statusCode: 200, data: body));
}

void main() {
  test('a sale reports the stamps the server added automatically', () async {
    final api = ApiClient(FakeTokens('t'));
    api.dio.interceptors.add(_Reply({
      'status': true,
      'data': {'id': 7, 'purchased_amount': 250, 'points_earned': 25},
      'stamp_cards': [
        {'stamp_card_id': 1, 'name': 'Coffee Club', 'filled_stamps': 4, 'total_stamps': 8, 'added': true, 'completed': false,
          'milestones_unlocked': [{'id': 1, 'status': 'active', 'count': 4, 'reward_text': 'Free cookie'}]},
      ],
    }));
    final r = await MerchantRepository(api, 'KEY12345').recordSale(customerId: 9, amount: 250, idempotencyKey: 'k');
    expect(r.stampCards, hasLength(1));
    expect(r.stampCards.single.stampCardId, 1);
    expect(r.stampCards.single.message, 'Stamp 4 of 8 added automatically · Free cookie unlocked');
  });

  test('an older server without stamp_cards still works', () async {
    final api = ApiClient(FakeTokens('t'));
    api.dio.interceptors.add(_Reply({'status': true, 'data': {'id': 7, 'purchased_amount': 250}}));
    final r = await MerchantRepository(api, 'KEY12345').recordSale(customerId: 9, amount: 250, idempotencyKey: 'k');
    expect(r.stampCards, isEmpty);
  });

  test('auto stamp messages for completion and a repeated sale', () {
    AutoStamp make({required bool added, required bool completed, int filled = 8}) =>
        AutoStamp(stampCardId: 1, name: 'Coffee Club', filled: filled, total: 8, added: added, completed: completed, unlocked: const ['Free latte']);
    expect(make(added: true, completed: true).message, 'Card complete! Reward is ready. · Free latte unlocked');
    expect(make(added: false, completed: false, filled: 5).message, 'Stamp 5 of 8 already added for this sale');
  });
}
