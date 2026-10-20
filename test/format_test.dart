import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/utils/format.dart';

void main() {
  group('Fmt.distance', () {
    test('metres under 1 km', () => expect(Fmt.distance(0.35), '350 m'));
    test('one decimal under 10 km', () => expect(Fmt.distance(1.24), '1.2 km'));
    test('whole km over 10', () => expect(Fmt.distance(12.7), '13 km'));
    test('very close', () => expect(Fmt.distance(0.02), 'Right here'));
    test('null when unknown', () => expect(Fmt.distance(null), isNull));
    test('garbage is ignored', () => expect(Fmt.distance(double.nan), isNull));
  });

  group('Fmt.money', () {
    test('rupee symbol, Indian grouping', () => expect(Fmt.money(125000, currency: '₹'), '₹1,25,000'));
    test('decimals kept when fractional', () => expect(Fmt.money(99.5), '₹99.50'));
    test('alphabetic currency gets a space', () => expect(Fmt.money(10, currency: 'AED'), 'AED 10'));
    test('empty currency falls back to rupee', () => expect(Fmt.money(5, currency: ' '), '₹5'));
  });

  group('coercion helpers', () {
    test('toInt handles strings and decimals', () {
      expect(toInt('12'), 12);
      expect(toInt('12.9'), 12);
      expect(toInt(null, 7), 7);
      expect(toInt(3.0), 3);
    });
    test('toBool accepts Laravel envelopes', () {
      expect(toBool(true), isTrue);
      expect(toBool('success'), isTrue);
      expect(toBool(1), isTrue);
      expect(toBool('error'), isFalse);
      expect(toBool(null), isFalse);
    });
    test('listOfMaps tolerates maps and lists', () {
      expect(listOfMaps([{'a': 1}, 'x', {'b': 2}]).length, 2);
      expect(listOfMaps({'k': {'a': 1}}).length, 1);
      expect(listOfMaps(null), isEmpty);
    });
    test('parseDate reads API formats', () {
      expect(Fmt.parseDate('2026-10-20T16:00:04.000000Z')?.year, 2026);
      expect(Fmt.parseDate('20 Oct 2026')?.day, 20);
      expect(Fmt.parseDate('nope'), isNull);
    });
  });

  test('maskPhone keeps last four digits', () => expect(Fmt.maskPhone('9876543210'), '••••3210'));
  test('initials', () {
    expect(Fmt.initials('Lakshmy K L'), 'LL');
    expect(Fmt.initials('Anagha'), 'A');
    expect(Fmt.initials(''), 'Y');
  });
}
