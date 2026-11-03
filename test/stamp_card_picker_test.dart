import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/sale_screen.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

Map<String, dynamic> _design(int id, String name, int total, [String? reward]) => {'id': id, 'name': name, 'total_stamps': total, 'final_reward': reward};

CustomerStampCard _progress(int cardId, int filled, int total, String status, {List<Map<String, dynamic>> milestones = const []}) =>
    CustomerStampCard(id: cardId * 10, stampCardId: cardId, name: 'x', totalStamps: total, filledStamps: filled, remaining: total - filled, status: status, milestones: milestones);

class _Repo extends MerchantRepository {
  _Repo(this.designs, this.progress) : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final List<Map<String, dynamic>> designs;
  final List<CustomerStampCard> progress;
  @override
  Future<RewardsMenu> rewardsMenu() async => RewardsMenu(currency: '₹', stampCards: designs);
  @override
  Future<List<CustomerStampCard>> customerStampCards(int customerId) async => progress;
}

/// Hosts the picker with its own selection state, like the purchase screen does.
class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Map<String, dynamic>? picked;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListView(children: [
          StampCardPicker(customerId: 9, selected: picked, onChanged: (v) => setState(() => picked = v)),
          Text('picked: ${picked?['name'] ?? 'none'}'),
        ]),
      );
}

Future<void> _pump(WidgetTester tester, _Repo repo) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [merchantRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(theme: AppTheme.light(), home: const _Host()),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('eligibleStampChoices', () {
    final designs = [_design(1, 'Regular Customer', 10), _design(2, 'Premium Customer', 15), _design(3, 'Special Offer', 5)];

    test('multiple cards: all eligible ones, the started card first with its progress', () {
      final out = eligibleStampChoices(designs, [_progress(2, 4, 15, 'pending', milestones: [{'count': 6, 'reward': 'Free coffee'}])]);
      expect(out.map((c) => c.name), ['Premium Customer', 'Regular Customer', 'Special Offer']);
      expect(out.first.subtitle, '4 of 15 stamps · next: Free coffee at 6');
      expect(out[1].subtitle, '10 stamps');
    });

    test('completed and claimed cards are not selectable', () {
      final out = eligibleStampChoices(designs, [_progress(1, 10, 10, 'active'), _progress(3, 5, 5, 'claimed')]);
      expect(out.map((c) => c.id), [2]);
    });

    test('no eligible card when every card is done', () {
      expect(eligibleStampChoices([_design(1, 'Only', 5)], [_progress(1, 5, 5, 'active')]), isEmpty);
    });
  });

  testWidgets('nothing is picked automatically; tap selects one card, tap again clears it', (tester) async {
    await _pump(tester, _Repo([_design(1, 'Regular Customer', 10, 'Free wash'), _design(2, 'Special Offer', 5)], [_progress(1, 3, 10, 'pending')]));

    expect(find.text('Stamp card'), findsOneWidget);
    expect(find.text("Tap a card to add this bill's stamp. Never required."), findsOneWidget);
    expect(find.text('picked: none'), findsOneWidget);
    expect(find.text('3 of 10 stamps → Free wash'), findsOneWidget);
    expect(find.text('5 stamps'), findsOneWidget);

    await tester.tap(find.text('Special Offer'));
    await tester.pumpAndSettle();
    expect(find.text('picked: Special Offer'), findsOneWidget);

    // Only one card per bill: picking another replaces the first.
    await tester.tap(find.text('Regular Customer'));
    await tester.pumpAndSettle();
    expect(find.text('picked: Regular Customer'), findsOneWidget);

    await tester.tap(find.text('Regular Customer'));
    await tester.pumpAndSettle();
    expect(find.text('picked: none'), findsOneWidget);
  });

  testWidgets('single card is shown and selectable', (tester) async {
    await _pump(tester, _Repo([_design(1, 'reward', 6, 'offer')], const []));
    expect(find.text('6 stamps → offer'), findsOneWidget);
    await tester.tap(find.text('reward'));
    await tester.pumpAndSettle();
    expect(find.text('picked: reward'), findsOneWidget);
  });

  testWidgets('clean empty state when every card is complete, no "None" option', (tester) async {
    await _pump(tester, _Repo([_design(1, 'Regular Customer', 10)], [_progress(1, 10, 10, 'active')]));
    expect(find.text('No stamp card to add'), findsOneWidget);
    expect(find.text('None'), findsNothing);
    expect(find.text('Regular Customer'), findsNothing);
  });

  testWidgets('empty state when the shop has no active stamp cards', (tester) async {
    await _pump(tester, _Repo(const [], const []));
    expect(find.text('No stamp card to add'), findsOneWidget);
    expect(find.text('No active stamp cards yet. Create one in Rewards.'), findsOneWidget);
    expect(find.text('None'), findsNothing);
  });
}
