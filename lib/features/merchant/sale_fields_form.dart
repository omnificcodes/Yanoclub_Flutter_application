import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';

/// Inputs for the shop's industry sale fields (vehicle number for car wash…).
/// Renders nothing when the shop's industry has none. Values are reported up
/// through [onChanged] on every keystroke, keyed by [SaleField.key].
class SaleFieldsForm extends StatefulWidget {
  const SaleFieldsForm({super.key, required this.fields, required this.values, required this.onChanged, this.showErrors = false});
  final List<SaleField> fields;
  final Map<String, String> values;
  final void Function(String key, String value) onChanged;

  /// Highlight empty required fields (after a submit attempt).
  final bool showErrors;

  /// Required fields still empty in [values].
  static List<SaleField> missing(List<SaleField> fields, Map<String, String> values) => fields.where((f) => f.required && (values[f.key] ?? '').trim().isEmpty).toList();

  @override
  State<SaleFieldsForm> createState() => _SaleFieldsFormState();
}

class _SaleFieldsFormState extends State<SaleFieldsForm> {
  final Map<String, TextEditingController> _ctrls = {};

  TextEditingController _ctrl(SaleField f) => _ctrls.putIfAbsent(f.key, () => TextEditingController(text: widget.values[f.key] ?? ''));

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  IconData _icon(SaleField f) => switch (f.key) {
    'vehicle_number' => LucideIcons.carFront,
    _ => f.type == 'number' ? LucideIcons.hash : LucideIcons.clipboardList,
  };

  @override
  Widget build(BuildContext context) {
    if (widget.fields.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sale details', style: t.titleSmall),
          const SizedBox(height: Space.sm),
          for (final f in widget.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: f.type == 'select'
                  ? DropdownButtonFormField<String>(
                      value: (widget.values[f.key] ?? '').isEmpty ? null : widget.values[f.key],
                      decoration: InputDecoration(labelText: f.required ? f.label : '${f.label} (optional)', prefixIcon: Icon(_icon(f), size: 20), errorText: _error(f)),
                      items: [for (final o in f.options) DropdownMenuItem(value: o.value, child: Text(o.label))],
                      onChanged: (v) => widget.onChanged(f.key, v ?? ''),
                    )
                  : TextField(
                      key: ValueKey('sale-field-${f.key}'),
                      controller: _ctrl(f),
                      keyboardType: f.type == 'number' ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
                      textCapitalization: f.uppercase ? TextCapitalization.characters : TextCapitalization.sentences,
                      maxLength: f.type == 'number' ? null : f.max,
                      inputFormatters: [if (f.uppercase) _UpperCase(), if (f.type == 'number') FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$'))],
                      decoration: InputDecoration(
                        labelText: f.required ? f.label : '${f.label} (optional)',
                        hintText: f.placeholder,
                        prefixIcon: Icon(_icon(f), size: 20),
                        counterText: '',
                        errorText: _error(f),
                      ),
                      onChanged: (v) => widget.onChanged(f.key, v),
                    ),
            ),
        ],
      ),
    );
  }

  String? _error(SaleField f) => widget.showErrors && f.required && (widget.values[f.key] ?? '').trim().isEmpty ? '${f.label} is required' : null;
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// "KL 07 AB 1234" style chips for a sale's captured details (lists, receipts).
class SaleFieldChips extends StatelessWidget {
  const SaleFieldChips({super.key, required this.values, this.dense = false});
  final List<SaleFieldValue> values;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final v in values)
          Container(
            padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 9, vertical: dense ? 2 : 4),
            decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(Radii.pill)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(v.key == 'vehicle_number' ? LucideIcons.carFront : LucideIcons.tag, size: dense ? 11 : 13, color: AppColors.slate600),
                const SizedBox(width: 4),
                Text(
                  v.value,
                  semanticsLabel: '${v.label} ${v.value}',
                  style: TextStyle(fontSize: dense ? 10.5 : 12, fontWeight: FontWeight.w700, color: AppColors.slate700, letterSpacing: 0.3),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
