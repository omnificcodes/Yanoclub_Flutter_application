import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/merchant/plate_scanner.dart';
import 'package:yanoclub_flutter/features/merchant/sale_fields_form.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

/// Reading a vehicle number plate with the camera (car wash / automotive shops).
/// The camera itself cannot run in a test; what is covered is turning OCR text
/// into a plate, and the button that offers the camera only where it belongs.
void main() {
  group('PlateReader', () {
    test('reads clean plates in the usual spellings', () {
      expect(PlateReader.read('KL 07 AB 1234'), 'KL 07 AB 1234');
      expect(PlateReader.read('KL07AB1234'), 'KL 07 AB 1234');
      expect(PlateReader.read('KL-07-AB-1234'), 'KL 07 AB 1234');
      expect(PlateReader.read('kl 7 a 1234'), 'KL 7 A 1234');
      expect(PlateReader.read('DL 1C AA 1234'), 'DL 1 CAA 1234');
      expect(PlateReader.read('MH 12 DE 1433'), 'MH 12 DE 1433');
    });

    test('reads a two-row plate and ignores the IND strip and other text', () {
      expect(PlateReader.read('IND\nKL 07\nAB 1234'), 'KL 07 AB 1234');
      expect(PlateReader.read('POPULAR MOTORS\nKL 58 R 9900\nKOCHI'), 'KL 58 R 9900');
      expect(PlateReader.read('INDKL07AB1234'), 'KL 07 AB 1234');
    });

    test('repairs the usual OCR slips by position', () {
      expect(PlateReader.read('KL O7 AB I234'), 'KL 07 AB 1234'); // O for 0, I for 1 in digit positions
      expect(PlateReader.read('KL 07 A8 1234'), 'KL 07 AB 1234'); // 8 for B in a letter position
      expect(PlateReader.read('KL 07 AB 12S4'), 'KL 07 AB 1254'); // S for 5
      expect(PlateReader.candidates('KL O7 AB I234').first.repairs, 2);
      expect(PlateReader.candidates('KL 07 AB 1234').first.repairs, 0);
    });

    test('reads Bharat series plates', () {
      expect(PlateReader.read('22 BH 1234 AA'), '22 BH 1234 AA');
      expect(PlateReader.read('22BH1234A'), '22 BH 1234 A');
    });

    test('rejects words, phone numbers and unknown state codes', () {
      expect(PlateReader.read('CAR WASH OPEN'), isNull);
      expect(PlateReader.read('9847012345'), isNull);
      expect(PlateReader.read('XX 07 AB 1234'), isNull);
      expect(PlateReader.read('KL 00 AB 1234'), isNull);
      expect(PlateReader.read(''), isNull);
      expect(PlateReader.read('PREMIUM DETAILING CLUB'), isNull);
    });

    test('prefers the reading that needed no repair', () {
      final found = PlateReader.candidates('KL 07 AB 1234\nKL O7 AB 1Z34');
      expect(found.first.plate, 'KL 07 AB 1234');
      expect(found.first.repairs, 0);
    });
  });

  group('sale field', () {
    Widget wrap(Widget child) => MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)));

    test('the catalogue says which field the camera can read', () {
      final c = Catalog.fromJson({
        'currency': '₹',
        'categories': [],
        'sale_fields': [
          {'key': 'vehicle_number', 'label': 'Vehicle number', 'type': 'text', 'uppercase': true, 'scan': 'plate'},
          {'key': 'table_number', 'label': 'Table', 'type': 'text'},
        ],
      });
      expect(c.saleFields[0].scan, 'plate');
      expect(c.saleFields[1].scan, isNull);
    });

    testWidgets('only a plate field gets the camera button', (tester) async {
      const plate = SaleField(key: 'vehicle_number', label: 'Vehicle number', uppercase: true, scan: 'plate');
      const table = SaleField(key: 'table_number', label: 'Table');
      await tester.pumpWidget(wrap(SaleFieldsForm(fields: const [plate, table], values: const {}, onChanged: (_, _) {})));
      expect(find.byKey(const ValueKey('sale-field-vehicle_number-scan')), plateScannerSupported ? findsOneWidget : findsNothing);
      expect(find.byKey(const ValueKey('sale-field-table_number-scan')), findsNothing);
      expect(find.byTooltip('Read the number plate with the camera'), plateScannerSupported ? findsOneWidget : findsNothing);
    });

    testWidgets('an older server without "scan" shows a plain input', (tester) async {
      const field = SaleField(key: 'vehicle_number', label: 'Vehicle number', uppercase: true);
      await tester.pumpWidget(wrap(SaleFieldsForm(fields: const [field], values: const {}, onChanged: (_, _) {})));
      expect(find.byKey(const ValueKey('sale-field-vehicle_number-scan')), findsNothing);
    });
  });
}
