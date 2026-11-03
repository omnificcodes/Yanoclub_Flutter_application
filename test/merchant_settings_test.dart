import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/settings_screens.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final List<Map<String, dynamic>> saved = [];
  final List<String> calls = [];

  @override
  Future<Map<String, dynamic>> profileDetails() async => _profile;
  @override
  Future<Map<String, dynamic>> updateProfileDetails(Map<String, dynamic> fields) async {
    saved.add(fields);
    return {..._profile, ...fields};
  }

  @override
  Future<Map<String, dynamic>> settings() async => _settings;
  @override
  Future<void> setNotification(String type, bool enabled) async => calls.add('notify:$type:$enabled');
  @override
  Future<void> setDailyReport(bool enabled) async => calls.add('daily:$enabled');
}

final _profile = <String, dynamic>{
  'name': 'Vishnu',
  'email': 'v@example.com',
  'phone': '9876543210',
  'business_name': 'CASH-WA',
  'tagline': 'Fresh bakes daily',
  'address': 'MG Road',
  'hours': {
    'mon': {'closed': false, 'open': '09:00', 'close': '21:00'},
    'sun': {'closed': true},
  },
  'amenities': ['parking'],
  'amenity_options': [
    {'key': 'parking', 'label': 'Parking'},
    {'key': 'wifi', 'label': 'Free Wi-Fi'},
  ],
  'gallery': [],
  'logo_url': null,
  'cover_url': null,
};

final _settings = <String, dynamic>{
  'is_public': true,
  'currency': '₹',
  'reward': {'point_value': 10, 'value_per_point': 0.1},
  'redeem_rules': {'minimum_redeem_points': 100, 'maximum_redeem_points_per_bill': null, 'redeem_percentage_limit': 50},
  'tax': null,
  'tax_lines': [],
  'google_review_point': 25,
  'daily_report_enabled': false,
  'notifications': {'sms_enabled': true, 'email_enabled': true, 'whatsapp_enabled': false},
  'customer_segments': {'high_value_spent': null},
};

Widget _app(_Repo repo, Widget home) => ProviderScope(
      overrides: [merchantRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    );

void main() {
  testWidgets('profile settings loads every web section and saves the edited form', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final repo = _Repo();
    await tester.pumpWidget(_app(repo, const ProfileSettingsScreen()));
    await tester.pumpAndSettle();

    for (final s in ['Logo & cover photo', 'Your details', 'Business', 'Location', 'Opening hours', 'Amenities', 'Photo gallery', 'Links & social']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.widgetWithText(TextFormField, 'Fresh bakes daily'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Fresh bakes daily'), 'Best filter coffee');
    await tester.tap(find.widgetWithText(FilterChip, 'Free Wi-Fi'));
    await tester.pump();
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();

    expect(repo.saved, hasLength(1));
    final f = repo.saved.single;
    expect(f['tagline'], 'Best filter coffee');
    expect(f['business_name'], 'CASH-WA');
    expect(f['amenities'], containsAll(['parking', 'wifi']));
    expect((f['hours'] as Map)['mon'], {'closed': false, 'open': '09:00', 'close': '21:00'});
    expect((f['hours'] as Map)['sun'], {'closed': true});
  });

  testWidgets('profile settings refuses to save without a business name', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final repo = _Repo();
    await tester.pumpWidget(_app(repo, const ProfileSettingsScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'CASH-WA'), '');
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(repo.saved, isEmpty);
    expect(find.text('Required'), findsOneWidget);
  });

  testWidgets('system settings shows the web settings and toggles notifications', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final repo = _Repo();
    await tester.pumpWidget(_app(repo, const SystemSettingsScreen()));
    await tester.pumpAndSettle();

    for (final s in ['Currency', 'Point value', 'Redeem rules', 'Tax on bills', 'Google review points', 'Customer segments', 'Daily report']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.textContaining('Min 100 pts'), findsOneWidget);
    expect(find.textContaining('25 points for a Google review'), findsOneWidget);

    await tester.tap(find.widgetWithText(SwitchListTile, 'WhatsApp to customers'));
    await tester.tap(find.widgetWithText(SwitchListTile, 'Daily report'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['notify:whatsapp:true', 'daily:true']);
  });
}
