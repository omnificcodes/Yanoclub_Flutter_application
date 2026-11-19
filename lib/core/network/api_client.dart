import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../security/token_storage.dart';
import 'api_exception.dart';

/// Single Dio instance for the whole app.
///
/// - Attaches the bearer token when one is stored.
/// - Converts every failure into [ApiException] with the server's message.
/// - Fires [onUnauthorized] once when the server says the token is dead, so
///   the session controller can drop to guest mode.
/// - Debug logging strips Authorization headers and never logs bodies of
///   auth endpoints.
class ApiClient {
  ApiClient(this._tokens, {void Function()? onUnauthorized}) : _onUnauthorized = onUnauthorized {
    _dio = Dio(BaseOptions(
      baseUrl: AppConfig.apiRoot,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      sendTimeout: AppConfig.receiveTimeout,
      headers: {'Accept': 'application/json', 'X-Requested-With': 'XMLHttpRequest', 'X-YanoClub-Client': 'app/${AppConfig.clientVersion}'},
      validateStatus: (_) => true,
    ));
    _dio.interceptors.add(InterceptorsWrapper(onRequest: _onRequest, onResponse: _onResponse));
  }

  final TokenStorage _tokens;
  final void Function()? _onUnauthorized;
  late final Dio _dio;

  Dio get dio => _dio;

  static const _authPaths = ['/auth/', '/login', '/signup', '/password', '/account/delete'];

  Future<void> _onRequest(RequestOptions o, RequestInterceptorHandler h) async {
    if (o.extra['noAuth'] != true) {
      final token = await _tokens.read();
      if (token != null && token.isNotEmpty) o.headers['Authorization'] = 'Bearer $token';
    }
    if (kDebugMode) {
      final sensitive = _authPaths.any(o.path.contains);
      debugPrint('→ ${o.method} ${o.path}${sensitive ? '' : ' ${_short(o.queryParameters)}'}');
    }
    h.next(o);
  }

  void _onResponse(Response r, ResponseInterceptorHandler h) {
    if (kDebugMode) debugPrint('← ${r.statusCode} ${r.requestOptions.path}');
    if (r.statusCode == 401 && r.requestOptions.extra['noAuth'] != true && r.requestOptions.extra['allow401'] != true) {
      _onUnauthorized?.call();
    }
    h.next(r);
  }

  String _short(Map<String, dynamic> q) => q.isEmpty ? '' : q.toString();

  // ── public helpers ───────────────────────────────────────────────────────

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
    bool noAuth = false,
  }) =>
      _send(() => _dio.get(path, queryParameters: query, cancelToken: cancelToken, options: Options(extra: {'noAuth': noAuth})));

  Future<Map<String, dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
    bool noAuth = false,
    bool allow401 = false,
  }) =>
      _send(() => _dio.post(path, data: data, queryParameters: query, cancelToken: cancelToken, options: Options(extra: {'noAuth': noAuth, 'allow401': allow401})));

  Future<Map<String, dynamic>> put(String path, {Object? data}) => _send(() => _dio.put(path, data: data));

  Future<Map<String, dynamic>> patch(String path, {Object? data}) => _send(() => _dio.patch(path, data: data));

  Future<Map<String, dynamic>> delete(String path, {Object? data}) => _send(() => _dio.delete(path, data: data));

  Future<Map<String, dynamic>> _send(Future<Response> Function() run) async {
    Response r;
    try {
      r = await run();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw ApiException('Request cancelled', isNetwork: true);
      }
      throw ApiException(
        'Could not reach YanoClub. Check your connection and try again.',
        isNetwork: true,
      );
    }

    final body = r.data;
    final status = r.statusCode ?? 0;
    if (body is! Map<String, dynamic>) {
      // An HTML error page, a proxy response or a half-written body must never
      // read as "success with no data": that would render empty lists silently.
      throw ApiException(status >= 200 && status < 300 ? 'Unexpected reply from YanoClub. Please try again.' : _fallback(status), statusCode: status);
    }
    final map = body;

    if (status >= 200 && status < 300) {
      // Laravel-style envelopes: status true / 'success' / 'info'.
      final s = map['status'];
      final ok = s == null || s == true || s == 'success' || s == 'info';
      if (!ok) {
        throw ApiException(_message(map) ?? 'Something went wrong.', statusCode: status, errors: _errors(map));
      }
      return map;
    }

    throw ApiException(
      _message(map) ?? _fallback(status),
      statusCode: status,
      errors: _errors(map),
      retryAfter: (map['retry_after'] as num?)?.toInt(),
    );
  }

  static String? _message(Map<String, dynamic> map) {
    final m = map['message'];
    if (m is String && m.isNotEmpty) return m;
    final errors = _errors(map);
    if (errors != null && errors.isNotEmpty) return errors.values.first.first;
    return null;
  }

  static Map<String, List<String>>? _errors(Map<String, dynamic> map) {
    final e = map['errors'];
    if (e is! Map) return null;
    return e.map((k, v) => MapEntry(k.toString(), v is List ? v.map((x) => x.toString()).toList() : [v.toString()]));
  }

  static String _fallback(int status) => switch (status) {
        401 => 'Please sign in to continue.',
        403 => 'You do not have access to this.',
        404 => 'Not found.',
        422 => 'Please check the details and try again.',
        429 => 'Too many attempts. Please wait a moment.',
        >= 500 => 'YanoClub is having trouble right now. Please try again shortly.',
        _ => 'Something went wrong.',
      };
}
