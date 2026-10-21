import '../../core/network/api_client.dart';
import '../../core/utils/format.dart';
import '../models/session.dart';

class OtpSendResult {
  const OtpSendResult({required this.message, required this.resendSeconds, required this.expiryMinutes, required this.masked, this.channels = const {}});
  final String message;
  final int resendSeconds;
  final int expiryMinutes;
  final String masked;
  final Map<String, String> channels;

  bool get sentOnWhatsApp => channels['whatsapp'] == 'sent';
  bool get sentOnSms => channels['sms'] == 'sent';
  bool get sentOnEmail => channels['email'] == 'sent';
}

class OtpVerifyResult {
  const OtpVerifyResult({this.token, this.session, this.signupToken});
  final String? token;
  final AppSession? session;
  final String? signupToken;
  bool get requiresProfile => signupToken != null;
}

class Country {
  const Country({required this.dialCode, required this.iso, required this.name, required this.length});
  final String dialCode;
  final String iso;
  final String name;
  final int length;

  String get flag => iso.toUpperCase().codeUnits.map((c) => String.fromCharCode(c + 127397)).join();

  static const fallback = [
    Country(dialCode: '91', iso: 'IN', name: 'India', length: 10),
    Country(dialCode: '971', iso: 'AE', name: 'UAE', length: 9),
    Country(dialCode: '966', iso: 'SA', name: 'Saudi Arabia', length: 9),
    Country(dialCode: '974', iso: 'QA', name: 'Qatar', length: 8),
    Country(dialCode: '965', iso: 'KW', name: 'Kuwait', length: 8),
    Country(dialCode: '968', iso: 'OM', name: 'Oman', length: 8),
    Country(dialCode: '973', iso: 'BH', name: 'Bahrain', length: 8),
  ];
}

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Future<List<Country>> countries() async {
    final r = await _api.get('/public/config', noAuth: true);
    final list = listOfMaps(mapOf(r['data'])['countries'])
        .map((c) => Country(dialCode: toStr(c['dial_code']) ?? '', iso: toStr(c['iso']) ?? '', name: toStr(c['name']) ?? '', length: toInt(c['length'], 10)))
        .toList();
    return list.isEmpty ? Country.fallback : list;
  }

  Future<OtpSendResult> sendOtp({required String countryCode, required String phone}) async {
    final r = await _api.post('/auth/otp/send', data: {'country_code': countryCode, 'phone': phone}, noAuth: true);
    final channels = mapOf(r['channels']).map((k, v) => MapEntry(k, v.toString()));
    return OtpSendResult(
      message: toStr(r['message']) ?? 'Code sent.',
      resendSeconds: toInt(r['resend_seconds'], 30),
      expiryMinutes: toInt(r['expiry_minutes'], 5),
      masked: toStr(r['masked']) ?? '+$countryCode $phone',
      channels: channels,
    );
  }

  Future<OtpVerifyResult> verifyOtp({required String countryCode, required String phone, required String otp, String? businessKey}) async {
    final r = await _api.post('/auth/otp/verify', data: {
      'country_code': countryCode,
      'phone': phone,
      'otp': otp,
      if (businessKey != null) 'business_key': businessKey,
    }, noAuth: true);
    if (toBool(r['requires_profile'])) return OtpVerifyResult(signupToken: toStr(r['signup_token']));
    return OtpVerifyResult(token: toStr(r['token']), session: AppSession.fromJson(mapOf(r['data'])));
  }

  Future<OtpVerifyResult> completeSignup({required String signupToken, required String name, String? email, String? businessKey}) async {
    final r = await _api.post('/auth/otp/complete', data: {
      'signup_token': signupToken,
      'name': name,
      if (email != null && email.isNotEmpty) 'email': email,
      if (businessKey != null) 'business_key': businessKey,
    }, noAuth: true);
    return OtpVerifyResult(token: toStr(r['token']), session: AppSession.fromJson(mapOf(r['data'])));
  }

  /// Existing email + password login (owners/staff created on the web).
  Future<OtpVerifyResult> loginWithPassword({required String email, required String password}) async {
    final r = await _api.post('/login', data: {'email': email, 'password': password}, noAuth: true);
    return OtpVerifyResult(token: toStr(r['token']));
  }

  /// Registers a shop owner through the existing /api/signup contract
  /// (`industry` is the business display name on the backend).
  Future<OtpVerifyResult> registerBusiness({
    required String businessName,
    required String ownerName,
    required String email,
    required String phone,
    required String countryCode,
    required String password,
  }) async {
    final r = await _api.post('/signup', data: {
      'name': ownerName,
      'email': email,
      'phone': phone,
      'country_code': countryCode,
      'password': password,
      'password_confirmation': password,
      'industry': businessName,
    }, noAuth: true);
    return OtpVerifyResult(token: toStr(r['token']));
  }

  Future<AppSession> me() async {
    final r = await _api.get('/mobile/me');
    return AppSession.fromJson(mapOf(r['data']));
  }

  Future<void> logout() async {
    try {
      await _api.post('/logout', allow401: true);
    } catch (_) {
      // The local token is wiped regardless; a dead server token is harmless.
    }
  }

  Future<void> deleteAccount(String otp) => _api.post('/mobile/account/delete', data: {'otp': otp});

  Future<Map<String, dynamic>> updateProfile({String? name, String? email, String? birthday}) async {
    final r = await _api.post('/customer/profileDetails-update', data: {
      if (name != null) 'name': name,
      if (email != null && email.isNotEmpty) 'email': email,
      if (birthday != null) 'birthday': birthday,
    });
    return mapOf(r['data']);
  }
}
