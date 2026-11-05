import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/merchant/sale_fields_form.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)));

  test('catalogue carries the industry sale fields; older servers send none', () {
    final c = Catalog.fromJson({
      'currency': '₹',
      'tax_enabled': false,
      'categories': [],
      'sale_fields': [
        {'key': 'vehicle_number', 'label': 'Vehicle number', 'type': 'text', 'required': false, 'max': 20, 'placeholder': 'KL 07 AB 1234', 'uppercase': true, 'options': []},
      ],
    });
    expect(c.saleFields.single.key, 'vehicle_number');
    expect(c.saleFields.single.uppercase, isTrue);
    expect(c.saleFields.single.max, 20);
    expect(Catalog.fromJson({'currency': '₹', 'categories': []}).saleFields, isEmpty);
  });

  test('transactions parse labelled sale field values', () {
    final tx = MerchantTransaction.fromJson({
      'id': 1,
      'purchased_amount': 500,
      'sale_fields': [
        {'key': 'vehicle_number', 'label': 'Vehicle number', 'value': 'KL 07 AB 1234'},
        {'key': 'empty', 'label': 'Empty', 'value': ''},
      ],
    });
    expect(tx.saleFields.length, 1);
    expect(tx.saleFields.single.value, 'KL 07 AB 1234');
    expect(MerchantTransaction.fromJson({'id': 2, 'purchased_amount': 1}).saleFields, isEmpty);
  });

  testWidgets('vehicle number input upper-cases as you type and reports the value', (tester) async {
    final values = <String, String>{};
    const field = SaleField(key: 'vehicle_number', label: 'Vehicle number', max: 20, placeholder: 'e.g. KL 01 A 1', uppercase: true);
    await tester.pumpWidget(wrap(StatefulBuilder(
      builder: (context, setState) => SaleFieldsForm(fields: const [field], values: values, onChanged: (k, v) => setState(() => values[k] = v)),
    )));

    expect(find.text('Sale details'), findsOneWidget);
    expect(find.text('Vehicle number (optional)'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('sale-field-vehicle_number')), 'kl 07 ab 1234');
    await tester.pump();
    expect(values['vehicle_number'], 'KL 07 AB 1234');
    expect(find.text('KL 07 AB 1234'), findsOneWidget);
  });

  testWidgets('required fields show an error after a submit attempt; no fields renders nothing', (tester) async {
    const field = SaleField(key: 'vehicle_number', label: 'Vehicle number', required: true);
    expect(SaleFieldsForm.missing(const [field], const {}), hasLength(1));
    expect(SaleFieldsForm.missing(const [field], const {'vehicle_number': 'KL 1'}), isEmpty);

    await tester.pumpWidget(wrap(SaleFieldsForm(fields: const [field], values: const {}, onChanged: (_, _) {}, showErrors: true)));
    expect(find.text('Vehicle number is required'), findsOneWidget);

    await tester.pumpWidget(wrap(SaleFieldsForm(fields: const [], values: const {}, onChanged: (_, _) {})));
    expect(find.text('Sale details'), findsNothing);
  });

  testWidgets('sales list chips show captured values', (tester) async {
    await tester.pumpWidget(wrap(const SaleFieldChips(values: [(key: 'vehicle_number', label: 'Vehicle number', value: 'KL 07 AB 1234')])));
    expect(find.text('KL 07 AB 1234'), findsOneWidget);
  });
}
