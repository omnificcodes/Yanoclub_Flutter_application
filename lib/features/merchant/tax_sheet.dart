import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';

/// Tax editor: on/off, one rate or several named components (CGST + SGST…).
/// Saves through the same setting the web dashboard edits.
Future<void> showTaxSheet(BuildContext context, WidgetRef ref, {double? current, List<TaxLine> currentLines = const []}) async {
  final result = await showAppSheet<_TaxResult>(context, child: _TaxSheet(current: current, currentLines: currentLines));
  if (result == null) return;
  final repo = ref.read(merchantRepositoryProvider);
  if (repo == null) return; // signed out meanwhile
  try {
    if (!result.enabled) {
      await repo.setTax(null);
    } else if (result.lines.length > 1) {
      await repo.setTaxLines(result.lines);
    } else {
      await repo.setTax(result.lines.first.percent);
    }
    ref.invalidate(merchantSettingsProvider);
    ref.invalidate(merchantCatalogProvider);
    if (context.mounted) {
      showToast(context, !result.enabled ? 'Tax turned off' : 'Tax set: ${result.lines.map((l) => '${l.name} ${l.percentLabel}').join(' + ')}');
    }
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}

class _TaxResult {
  const _TaxResult(this.enabled, this.lines);
  final bool enabled;
  final List<TaxLine> lines;
}

class _TaxSheet extends StatefulWidget {
  const _TaxSheet({this.current, this.currentLines = const []});
  final double? current;
  final List<TaxLine> currentLines;
  @override
  State<_TaxSheet> createState() => _TaxSheetState();
}

class _TaxSheetState extends State<_TaxSheet> {
  late bool _enabled = (widget.current ?? 0) > 0;
  late bool _split = widget.currentLines.length > 1;
  late final List<({TextEditingController name, TextEditingController percent})> _rows = _initialRows();

  List<({TextEditingController name, TextEditingController percent})> _initialRows() {
    String fmt(double? v) => v == null || v == 0 ? '' : (v % 1 == 0 ? v.toInt().toString() : v.toString());
    if (widget.currentLines.length > 1) {
      return [for (final l in widget.currentLines) (name: TextEditingController(text: l.name), percent: TextEditingController(text: fmt(l.percent)))];
    }
    return [
      (name: TextEditingController(text: widget.currentLines.isNotEmpty ? widget.currentLines.first.name : 'Tax'), percent: TextEditingController(text: fmt(widget.current))),
      (name: TextEditingController(text: 'SGST'), percent: TextEditingController()),
    ];
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.name.dispose();
      r.percent.dispose();
    }
    super.dispose();
  }

  List<TaxLine> get _lines {
    final rows = _split ? _rows : _rows.take(1);
    return [for (final r in rows) TaxLine(name: r.name.text.trim().isEmpty ? 'Tax' : r.name.text.trim(), percent: double.tryParse(r.percent.text) ?? 0)];
  }

  bool get _valid {
    if (!_enabled) return true;
    final lines = _lines;
    final total = lines.fold(0.0, (s, l) => s + l.percent);
    return lines.every((l) => l.percent > 0) && total <= 100;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final total = _lines.fold(0.0, (s, l) => s + l.percent);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Tax on bills', style: t.headlineSmall)),
      Text('Added to itemised bills at the counter and shown as separate lines. Points are earned on the final amount, exactly like the web POS.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.md),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: _enabled, title: const Text('Add tax at the counter', style: TextStyle(fontWeight: FontWeight.w600)), onChanged: (v) => setState(() => _enabled = v)),
      if (_enabled) ...[
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Single rate')), ButtonSegment(value: true, label: Text('Split (CGST + SGST)'))],
          selected: {_split},
          onSelectionChanged: (s) => setState(() {
            _split = s.first;
            if (_split && _rows.first.name.text.trim() == 'Tax') {
              _rows.first.name.text = 'CGST';
              // A common case: one rate entered, now split in two halves.
              final v = double.tryParse(_rows.first.percent.text);
              if (v != null && _rows[1].percent.text.isEmpty) {
                _rows.first.percent.text = _fmt(v / 2);
                _rows[1].percent.text = _fmt(v / 2);
              }
            }
          }),
          style: SegmentedButton.styleFrom(selectedBackgroundColor: AppColors.slate900, selectedForegroundColor: Colors.white, side: const BorderSide(color: AppColors.hairline)),
        ),
        const SizedBox(height: Space.md),
        for (var i = 0; i < (_split ? _rows.length : 1); i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(children: [
              if (_split) ...[
                Expanded(flex: 3, child: TextField(controller: _rows[i].name, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Name', isDense: true), onChanged: (_) => setState(() {}))),
                const SizedBox(width: Space.sm),
              ],
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _rows[i].percent,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}(\.\d{0,2})?$'))],
                  decoration: InputDecoration(labelText: _split ? 'Rate' : 'Tax rate', suffixText: '%', isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_split && _rows.length > 2) IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => setState(() => _rows.removeAt(i))),
            ]),
          ),
        if (_split) ...[
          Row(children: [
            if (_rows.length < 5)
              TextButton.icon(onPressed: () => setState(() => _rows.add((name: TextEditingController(), percent: TextEditingController()))), icon: const Icon(LucideIcons.plus, size: 16), label: const Text('Add component')),
            const Spacer(),
            Text('Total ${_fmt(total)}%', style: t.titleSmall?.copyWith(color: total > 100 ? AppColors.danger : AppColors.slate700)),
          ]),
        ],
      ],
      const SizedBox(height: Space.lg),
      GradientButton(label: 'Save', onPressed: _valid ? () => Navigator.pop(context, _TaxResult(_enabled, _lines)) : null),
    ]);
  }

  static String _fmt(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}
