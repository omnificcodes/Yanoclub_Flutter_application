import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';
import 'plate_scanner.dart';

/// Inputs for the shop's industry sale fields (vehicle number for car wash…).
/// Renders nothing when the shop's industry has none. Values are reported up
/// through [onChanged] on every keystroke, keyed by [SaleField.key].
class SaleFieldsForm extends StatefulWidget {
  const SaleFieldsForm({super.key, required this.fields, required this.values, required this.onChanged, this.showErrors = false, this.suggestions = const {}, this.sets = const [], this.columns = 1});

  /// 2 on the desktop desk: inputs sit two to a row when the card is wide enough; the
  /// "used before" chips still take a full row of their own.
  final int columns;

  /// What this customer brought before as whole things (a vehicle: number and name). One tap
  /// fills every field of the set. Fields covered by a set get no chips of their own.
  final List<SaleFieldSet> sets;

  /// Values this customer gave before, keyed by [SaleField.key]: shown as chips under the
  /// field, one tap fills it (a customer with several vehicles).
  final Map<String, List<String>> suggestions;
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

  /// Values changed from outside (a held bill resumed, a new sale started): show them.
  @override
  void didUpdateWidget(SaleFieldsForm old) {
    super.didUpdateWidget(old);
    for (final e in _ctrls.entries) {
      final v = widget.values[e.key] ?? '';
      if (e.value.text != v) e.value.value = TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length));
    }
  }

  void _pick(SaleField f, String value) {
    Haptics.select();
    _ctrl(f).value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    widget.onChanged(f.key, value);
  }

  static String _norm(String v) => v.replaceAll(RegExp(r'[\s\-]+'), '').toUpperCase();

  /// Keys that are offered through [SaleFieldsForm.sets], and the field the choices sit under.
  Set<String> get _setKeys => {for (final s in widget.sets) ...s.keys};
  String? get _setAnchor => widget.fields.where((f) => f.type != 'select' && _setKeys.contains(f.key)).firstOrNull?.key;

  /// The fields of the set are filled together; one the chosen set does not have is emptied,
  /// so the name of another vehicle never stays behind.
  void _pickSet(SaleFieldSet set) {
    Haptics.select();
    for (final f in widget.fields.where((f) => _setKeys.contains(f.key))) {
      final v = set[f.key] ?? '';
      if (f.type != 'select') _ctrl(f).value = TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length));
      widget.onChanged(f.key, v);
    }
  }

  bool _setChosen(SaleFieldSet set) {
    final id = set.keys.first;
    return _norm(widget.values[id] ?? '') == _norm(set[id] ?? '') && (set[id] ?? '').isNotEmpty;
  }

  /// Fields the camera can fill (a number plate, for car wash and automotive shops).
  bool _scannable(SaleField f) => f.scan == 'plate' && plateScannerSupported;

  Future<void> _scan(SaleField f) async {
    FocusScope.of(context).unfocus();
    final plate = await showPlateScanner(context);
    if (plate == null || !mounted) return;
    _pick(f, plate);
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  IconData _icon(SaleField f) => switch (f.key) {
    'vehicle_number' => LucideIcons.carFront,
    'vehicle_name' => LucideIcons.car,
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
          LayoutBuilder(builder: (context, box) {
            final half = widget.columns >= 2 && box.maxWidth >= 420 ? (box.maxWidth - 12) / 2 : box.maxWidth;
            return Wrap(spacing: 12, children: [
          for (final f in widget.fields) ...[
            SizedBox(width: half, child: Padding(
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
                        // The label stays on the border, so it never sits on top of the example text.
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        prefixIcon: Icon(_icon(f), size: 20),
                        suffixIcon: _scannable(f)
                            ? Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: IconButton(
                                  key: ValueKey('sale-field-${f.key}-scan'),
                                  tooltip: 'Read the number plate with the camera',
                                  icon: const Icon(LucideIcons.camera, size: 20, color: AppColors.blueDeep),
                                  style: IconButton.styleFrom(backgroundColor: AppColors.infoSoft, shape: const CircleBorder()),
                                  onPressed: () => _scan(f),
                                ),
                              )
                            : null,
                        counterText: '',
                        errorText: _error(f),
                      ),
                      onChanged: (v) => widget.onChanged(f.key, v),
                    ),
            )),
            if (f.key == _setAnchor)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Used before', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600)),
                    for (final s in widget.sets)
                      Builder(builder: (_) {
                        final on = _setChosen(s);
                        final id = s[s.keys.first] ?? '';
                        final rest = s.entries.skip(1).map((e) => e.value).join(' · ');
                        return Semantics(
                          button: true,
                          selected: on,
                          label: saleFieldSetLabel(s),
                          excludeSemantics: true,
                          child: Material(
                            color: on ? AppColors.infoSoft : Colors.white,
                            shape: StadiumBorder(side: BorderSide(color: on ? AppColors.blueDeep : AppColors.hairline, width: on ? 1.4 : 1)),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('sale-field-set-$id'),
                              onTap: () => _pickSet(s),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(on ? LucideIcons.check : _icon(f), size: 14, color: on ? AppColors.blueDeep : AppColors.slate500),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text.rich(
                                      TextSpan(children: [
                                        TextSpan(text: id, style: TextStyle(fontWeight: FontWeight.w700, color: on ? AppColors.blueDeep : AppColors.slate700, letterSpacing: 0.3)),
                                        if (rest.isNotEmpty) TextSpan(text: '  $rest', style: TextStyle(fontWeight: FontWeight.w500, color: on ? AppColors.blueDeep : AppColors.slate500)),
                                      ]),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            if (f.type != 'select' && !_setKeys.contains(f.key) && (widget.suggestions[f.key] ?? const []).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Used before', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600)),
                    for (final s in widget.suggestions[f.key]!)
                      Builder(builder: (_) {
                        final on = _norm(widget.values[f.key] ?? '') == _norm(s);
                        return Semantics(
                          button: true,
                          selected: on,
                          label: '${f.label} $s',
                          child: Material(
                            color: on ? AppColors.infoSoft : Colors.white,
                            shape: StadiumBorder(side: BorderSide(color: on ? AppColors.blueDeep : AppColors.hairline, width: on ? 1.4 : 1)),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('sale-field-${f.key}-suggest-$s'),
                              onTap: () => _pick(f, s),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(on ? LucideIcons.check : _icon(f), size: 14, color: on ? AppColors.blueDeep : AppColors.slate500),
                                  const SizedBox(width: 6),
                                  Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? AppColors.blueDeep : AppColors.slate700, letterSpacing: 0.3)),
                                ]),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
          ],
            ]);
          }),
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
