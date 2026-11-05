import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// A push notification as the app sees it: the `data` the server attached.
class PushMessage {
  const PushMessage(this.data);
  final Map<String, String> data;

  String? get type => data['type'];

  /// A new online order or booking for the shop (see docs/MOBILE_API.md in the backend).
  bool get isNewOrder => type == 'new_order';
}

/// What the app needs from the phone's push service. Firebase in the real app,
/// nothing on platforms without push, a fake in tests.
abstract class PushMessaging {
  /// `android` or `ios`: sent to the server with the token.
  String get platform;

  /// Connect to the push service. False when this build cannot receive pushes
  /// (web, desktop, or a build without the Firebase config files): the app then
  /// behaves exactly as it did before push existed.
  Future<bool> init();

  /// Ask the user to allow notifications. Shows the system prompt the first time only.
  Future<bool> requestPermission();

  /// This installation's push token, or null when none could be issued.
  Future<String?> token();

  /// Throw the token away so this device stops receiving pushes for the old session.
  Future<void> deleteToken();

  /// The push service replaced the token.
  Stream<String> get onTokenRefresh;

  /// A push arrived while the app was on screen (the system shows nothing then).
  Stream<PushMessage> get onForegroundMessage;

  /// The user tapped a notification while the app was in the background.
  Stream<PushMessage> get onOpened;

  /// The notification whose tap launched the app, if any.
  Future<PushMessage?> initialMessage();
}

/// Platforms without push. Every call is a harmless no-op.
class NoPushMessaging implements PushMessaging {
  const NoPushMessaging();

  @override
  String get platform => 'web';
  @override
  Future<bool> init() async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String?> token() async => null;
  @override
  Future<void> deleteToken() async {}
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Stream<PushMessage> get onForegroundMessage => const Stream.empty();
  @override
  Stream<PushMessage> get onOpened => const Stream.empty();
  @override
  Future<PushMessage?> initialMessage() async => null;
}

/// Firebase Cloud Messaging on Android and iOS.
///
/// Firebase is only touched after [init], and [init] simply answers false when the
/// build has no `google-services.json` / `GoogleService-Info.plist`, so the app still
/// builds and runs without a Firebase project.
class FirebasePushMessaging implements PushMessaging {
  bool? _ready;

  /// Android and iOS only. The web build keeps the in-app alert while the tab is open.
  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  FirebaseMessaging get _fm => FirebaseMessaging.instance;

  @override
  String get platform => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  @override
  Future<bool> init() async {
    final known = _ready;
    if (known != null) return known;
    if (!supported) return _ready = false;
    try {
      await Firebase.initializeApp();
      return _ready = true;
    } catch (e) {
      debugPrint('Push notifications are off: Firebase is not configured in this build ($e)');
      return _ready = false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    final settings = await _fm.requestPermission(alert: true, badge: true, sound: true);
    return settings.authorizationStatus == AuthorizationStatus.authorized || settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> token() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // FCM can only issue a token once Apple has handed over its own; that takes a moment after launch.
      for (var i = 0; i < 5; i++) {
        if (await _fm.getAPNSToken() != null) break;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    final token = await _fm.getToken();
    return (token == null || token.isEmpty) ? null : token;
  }

  @override
  Future<void> deleteToken() => _fm.deleteToken();

  @override
  Stream<String> get onTokenRefresh => _fm.onTokenRefresh;

  @override
  Stream<PushMessage> get onForegroundMessage => FirebaseMessaging.onMessage.map(_convert);

  @override
  Stream<PushMessage> get onOpened => FirebaseMessaging.onMessageOpenedApp.map(_convert);

  @override
  Future<PushMessage?> initialMessage() async {
    final m = await _fm.getInitialMessage();
    return m == null ? null : _convert(m);
  }

  static PushMessage _convert(RemoteMessage m) => PushMessage(m.data.map((k, v) => MapEntry(k, '$v')));
}
