/// A failed API call, normalised so screens can show one honest message.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.errors, this.isNetwork = false, this.retryAfter});

  final String message;
  final int? statusCode;

  /// Laravel validation errors: field → messages.
  final Map<String, List<String>>? errors;

  /// True when the request never reached the server (offline, timeout, DNS).
  /// For writes this means the outcome is UNKNOWN, not failed.
  final bool isNetwork;

  final int? retryAfter;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isValidation => statusCode == 422;
  bool get isRateLimited => statusCode == 429;

  String? firstFieldError(String field) => errors?[field]?.first;

  @override
  String toString() => 'ApiException($statusCode): $message';
}
