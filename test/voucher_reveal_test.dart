import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/core/widgets/common.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/customer/customer_providers.dart';
import 'package:yanoclub_flutter/features/vouchers/voucher_screens.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/repositories/customer_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// Scripted reveal endpoint: the only thing that may change reward state here.
class _Repo extends CustomerRepository {
  _Repo() : super(ApiClient(FakeTokens('t')));
  int calls = 0;
  Duration delay = const Duration(milliseconds: 60);
  ApiException? failWith;

  @override
  Future<RevealedVoucher> reveal(int assignmentId) async {
    calls++;
    await Future.delayed(delay);
    if (failWith != null) throw failWith!;
    return RevealedVoucher.fromJson({'code': 'FREE-LATTE', 'reward_type': 'plain'});
  }
}

VoucherAssignment _voucher({String type = 'normal'}) => VoucherAssignment.fromJson({
      'id': 42,
      'unique_id': 'VA-ABC12345',
      'status': 'pending',
      'is_expired': false,
      'voucher': {'id': 7, 'title': 'Free latte', 'type': type, 'reward_type': 'plain'},
      'business': {'id': 5, 'name': 'Bean Street'},
    });

Widget _app(_Repo repo, {String type = 'normal'}) => ProviderScope(
      overrides: [
        customerRepositoryProvider.overrideWithValue(repo),
        customerVouchersProvider.overrideWith((ref) async => [_voucher(type: type)]),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const VoucherDetailScreen(assignmentId: 42)),
    );

/// Moves a finger across the foil row by row in small steps, the way a real
/// scratch does, so most grid cells are visited.
Future<void> _scratchAcross(WidgetTester tester, Finder overlay) async {
  final box = tester.getRect(overlay);
  for (var y = box.top + 6; y < box.bottom - 2; y += box.height / 14) {
    final g = await tester.startGesture(Offset(box.left + 4, y));
    for (var x = box.left + 4; x < box.right - 4; x += box.width / 28) {
      await g.moveBy(Offset(box.width / 28, 0));
      await tester.pump(const Duration(milliseconds: 4));
    }
    await g.up();
    await tester.pump();
  }
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('gift voucher: two quick taps on "Show voucher code" make one reveal call', (tester) async {
    _tall(tester);
    final repo = _Repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.text('FREE-LATTE'), findsNothing);
    await tester.tap(find.text('Show voucher code'));
    await tester.pump(const Duration(milliseconds: 10));
    await tester.tap(find.byType(GradientButton), warnIfMissed: false); // label is a spinner while loading
    await tester.pump(const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    expect(repo.calls, 1);
    expect(find.text('FREE-LATTE'), findsOneWidget);
  });

  testWidgets('gift voucher: a failed reveal shows the server message and no code', (tester) async {
    _tall(tester);
    final repo = _Repo()..failWith = ApiException('Could not reach YanoClub. Check your connection and try again.', isNetwork: true);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show voucher code'));
    await tester.pumpAndSettle();
    expect(repo.calls, 1);
    expect(find.text('FREE-LATTE'), findsNothing);
    expect(find.textContaining('Could not reach'), findsOneWidget);
    expect(find.text('Show voucher code'), findsOneWidget); // can retry explicitly
  });

  testWidgets('scratch card: scratching past the threshold reveals once; more scratching never claims again', (tester) async {
    _tall(tester);
    final repo = _Repo();
    await tester.pumpWidget(_app(repo, type: 'scratch'));
    await tester.pumpAndSettle();
    final overlay = find.byType(ScratchOverlay);
    expect(overlay, findsOneWidget);
    // The threshold fires part-way through; the remaining strokes land while the
    // request is in flight and must not claim again.
    await _scratchAcross(tester, overlay);
    await tester.pumpAndSettle();
    expect(repo.calls, 1);
    expect(find.byType(ScratchOverlay), findsNothing); // foil gone only after the server answered
    expect(find.text('FREE-LATTE'), findsOneWidget);
  });

  testWidgets('scratch card: a failed reveal keeps the reward hidden and offers Try again (one more call)', (tester) async {
    _tall(tester);
    final repo = _Repo()..failWith = ApiException('Server error', statusCode: 500);
    await tester.pumpWidget(_app(repo, type: 'scratch'));
    await tester.pumpAndSettle();
    await _scratchAcross(tester, find.byType(ScratchOverlay));
    await tester.pumpAndSettle();
    expect(repo.calls, 1);
    expect(find.text('FREE-LATTE'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
    repo.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(repo.calls, 2);
    expect(find.text('FREE-LATTE'), findsOneWidget);
  });
}
