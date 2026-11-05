import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/push/push_messaging.dart';
import '../../core/push/push_registrar.dart';
import '../../core/security/token_storage.dart';
import '../../shared/models/session.dart';
import '../../shared/repositories/auth_repository.dart';
import '../../shared/repositories/customer_repository.dart';
import '../../shared/repositories/discovery_repository.dart';
import '../../shared/repositories/merchant_repository.dart';

// ── Dependency graph ───────────────────────────────────────────────────────

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(tokenStorageProvider), onUnauthorized: () => ref.read(sessionProvider.notifier).onServerRejectedToken());
});

/// The phone's push service: Firebase on Android and iOS, none elsewhere. Faked in tests.
final pushMessagingProvider = Provider<PushMessaging>((ref) => FirebasePushMessaging.supported ? FirebasePushMessaging() : const NoPushMessaging());

/// Registers this device for new-order pushes while a merchant is signed in.
final pushRegistrarProvider = Provider<PushRegistrar>((ref) {
  final registrar = PushRegistrar(ref.watch(apiClientProvider), ref.watch(pushMessagingProvider));
  ref.onDispose(registrar.dispose);
  return registrar;
});

final authRepositoryProvider = Provider((ref) => AuthRepository(ref.watch(apiClientProvider)));
final discoveryRepositoryProvider = Provider((ref) => DiscoveryRepository(ref.watch(apiClientProvider)));
final customerRepositoryProvider = Provider((ref) => CustomerRepository(ref.watch(apiClientProvider)));

/// Only available while a merchant is signed in; screens behind the merchant
/// route guard can `ref.watch(merchantRepositoryProvider)!`.
final merchantRepositoryProvider = Provider<MerchantRepository?>((ref) {
  final key = ref.watch(sessionProvider).value?.merchant?.businessKey;
  if (key == null || key.isEmpty) return null;
  return MerchantRepository(ref.watch(apiClientProvider), key);
});

// ── Session ────────────────────────────────────────────────────────────────

/// `null` = guest. Loading only during the initial restore at launch.
class SessionController extends AsyncNotifier<AppSession?> {
  bool _handling401 = false;

  @override
  Future<AppSession?> build() async {
    final token = await ref.read(tokenStorageProvider).read();
    if (token == null || token.isEmpty) return null;
    try {
      final session = await ref.read(authRepositoryProvider).me();
      _syncPush(session);
      return session;
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await ref.read(tokenStorageProvider).clear();
        return null;
      }
      // Offline at launch: keep the token, show guest UI until a retry succeeds.
      return null;
    }
  }

  AppSession? get current => state.value;
  bool get isSignedIn => current != null;

  Future<void> establish(String token, AppSession? session) async {
    await ref.read(tokenStorageProvider).write(token);
    final s = session ?? await ref.read(authRepositoryProvider).me();
    state = AsyncData(s);
    _invalidatePrivateData();
    _syncPush(s);
  }

  Future<void> refresh() async {
    if (!isSignedIn) return;
    try {
      state = AsyncData(await ref.read(authRepositoryProvider).me());
    } on ApiException catch (e) {
      if (e.isUnauthorized) await signOut(remote: false);
    }
  }

  void patch(AppSession Function(AppSession) fn) {
    final c = current;
    if (c != null) state = AsyncData(fn(c));
  }

  Future<void> signOut({bool remote = true}) async {
    // While the session is still valid: this device stops ringing for the shop's orders.
    await ref.read(pushRegistrarProvider).unregister(remote: remote);
    if (remote) await ref.read(authRepositoryProvider).logout();
    await ref.read(tokenStorageProvider).clear();
    state = const AsyncData(null);
    _invalidatePrivateData();
  }

  /// Merchants get new-order pushes on this device. Runs on its own: asking for
  /// notification permission must never hold up the launch or a sign-in.
  void _syncPush(AppSession session) {
    unawaited(ref.read(pushRegistrarProvider).sync(isMerchant: session.isMerchant));
  }

  /// Called by the API client on a 401 for an authenticated request.
  void onServerRejectedToken() {
    if (_handling401 || !isSignedIn) return;
    _handling401 = true;
    signOut(remote: false).whenComplete(() => _handling401 = false);
  }

  /// Any cached account-specific provider must be rebuilt on sign-in/out so a
  /// second account never sees the first one's wallet or sales.
  void _invalidatePrivateData() {
    for (final p in privateDataProviders) {
      ref.invalidate(p as dynamic);
    }
  }
}

final sessionProvider = AsyncNotifierProvider<SessionController, AppSession?>(SessionController.new);

/// Providers holding per-account data register themselves here.
final List<dynamic> privateDataProviders = [];
