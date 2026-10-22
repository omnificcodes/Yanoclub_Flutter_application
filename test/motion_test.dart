import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/widgets/motion.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Directionality(textDirection: TextDirection.ltr, child: child),
    );

void main() {
  testWidgets('FadeSlideIn starts invisible and settles to fully visible', (tester) async {
    await tester.pumpWidget(_wrap(const FadeSlideIn(child: Text('hi'))));
    final before = tester.widget<Opacity>(find.byType(Opacity)).opacity;
    expect(before, lessThan(0.5));
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('FadeSlideIn and CountUp skip animation when the OS asks for reduced motion', (tester) async {
    await tester.pumpWidget(_wrap(
      const Column(children: [FadeSlideIn(child: Text('hi')), CountUp(value: 460, style: TextStyle())]),
      reduceMotion: true,
    ));
    expect(find.byType(Opacity), findsNothing); // content shown directly
    expect(find.text('460'), findsOneWidget); // final value on the first frame
  });

  testWidgets('CountUp ends on the exact server value', (tester) async {
    await tester.pumpWidget(_wrap(const CountUp(value: 1234, style: TextStyle())));
    await tester.pumpAndSettle();
    expect(find.text('1234'), findsOneWidget);
  });
}
