import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// Captures the multipart body instead of sending it.
class _Capture extends Interceptor {
  FormData? form;
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    form = options.data as FormData?;
    handler.resolve(Response(requestOptions: options, statusCode: 201, data: {'status': true, 'data': {'id': 1}}));
  }
}

void main() {
  test('product photos are sent as images[] so PHP reads them as a list', () async {
    final api = ApiClient(FakeTokens('t'));
    final cap = _Capture();
    api.dio.interceptors.add(cap);
    await MerchantRepository(api, 'KEY12345').createProduct(
      name: 'Car wash',
      type: 'service',
      price: 500,
      images: [(filename: 'a.jpg', bytes: [1, 2, 3]), (filename: 'b.jpg', bytes: [4])],
    );
    expect(cap.form!.files.map((e) => e.key), ['images[]', 'images[]']);
    expect(cap.form!.fields.map((e) => e.key), isNot(contains('images')));
    expect(Map.fromEntries(cap.form!.fields)['required_price'], '500');
  });
}
