import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../auth/session_controller.dart';
import 'industry.dart';
import 'merchant_providers.dart';

/// Products & services: the same catalogue the web dashboard manages.
/// Items with a price show up on the POS; items with points/visits become
/// redeemable rewards on the customer's page.
class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(sessionProvider).value?.merchant;
    final theme = IndustryTheme.of(m?.category);
    final items = ref.watch(merchantProductsProvider);
    final currency = m?.currency ?? '₹';
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: Text(theme.itemsLabel)),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        onPressed: () => showAddProductSheet(context, ref),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add item'),
      ),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(merchantProductsProvider.future).then((_) {}).catchError((_) {}),
        child: items.when(
          loading: () => const SkeletonList(count: 5, height: 76),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(merchantProductsProvider))]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: [
                EmptyState(icon: theme.icon, title: 'No ${theme.itemsLabel.toLowerCase()} yet', message: 'Add what you sell. Priced items appear on the counter; items with points become rewards customers can redeem.', actionLabel: 'Add item', action: () => showAddProductSheet(context, ref)),
              ]);
            }
            final grouped = <String, List<Map<String, dynamic>>>{};
            for (final p in list) {
              grouped.putIfAbsent(toStr(p['category_name']) ?? (p['type'] == 'service' ? 'Services' : 'Uncategorised'), () => []).add(p);
            }
            final keys = grouped.keys.toList()..sort();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
              children: [
                Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: Text('${Fmt.plural(list.length, 'item')} · ${list.where((p) => toBool(p['active'])).length} active', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
                for (final k in keys) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(0, Space.md, 0, Space.sm), child: Text(k, style: t.titleMedium)),
                  for (var i = 0; i < grouped[k]!.length; i++)
                    Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: FadeSlideIn(index: i, child: _ProductRow(p: grouped[k]![i], currency: currency, theme: theme))),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({required this.p, required this.currency, required this.theme});
  final Map<String, dynamic> p;
  final String currency;
  final IndustryTheme theme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final images = listOfMaps(p['images']);
    final price = toDouble(p['price']) ?? 0;
    final points = toInt(p['points']);
    final visits = toInt(p['visits']);
    final active = toBool(p['active']);
    final bits = [if (price > 0) Fmt.money(price, currency: currency), if (points > 0) '$points pts reward', if (visits > 0) 'free after $visits ${theme.visitNounPlural}'];
    return Opacity(
      opacity: active ? 1 : 0.55,
      child: SurfaceCard(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          NetImage(url: images.isEmpty ? null : toStr(images.first['url']), width: 52, height: 52, radius: 14, fallbackIcon: p['type'] == 'service' ? LucideIcons.sparkles : theme.icon),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(toStr(p['name']) ?? '', style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(bits.isEmpty ? 'No price set' : bits.join(' · '), style: t.bodySmall?.copyWith(color: bits.isEmpty ? AppColors.warning : AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
          ])),
          Switch(
            value: active,
            onChanged: (_) async {
              try {
                await ref.read(merchantRepositoryProvider)!.toggleProduct(toInt(p['id']));
                ref.invalidate(merchantProductsProvider);
                ref.invalidate(merchantCatalogProvider);
              } on ApiException catch (e) {
                if (context.mounted) showToast(context, e.message, error: true);
              }
            },
          ),
          IconButton(
            icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.slate400),
            onPressed: () async {
              final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(title: Text('Delete "${p['name']}"?'), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))]));
              if (ok != true) return;
              try {
                await ref.read(merchantRepositoryProvider)!.deleteProduct(toInt(p['id']));
                ref.invalidate(merchantProductsProvider);
                ref.invalidate(merchantCatalogProvider);
              } on ApiException catch (e) {
                if (context.mounted) showToast(context, e.message, error: true);
              }
            },
          ),
        ]),
      ),
    );
  }
}

Future<void> showAddProductSheet(BuildContext context, WidgetRef ref) async {
  final created = await showAppSheet<bool>(context, child: const _AddProductSheet());
  if (created == true) {
    ref.invalidate(merchantProductsProvider);
    ref.invalidate(merchantCatalogProvider);
    if (context.mounted) showToast(context, 'Item added');
  }
}

class _AddProductSheet extends ConsumerStatefulWidget {
  const _AddProductSheet();
  @override
  ConsumerState<_AddProductSheet> createState() => _AddProductSheetState();
}

class _AddProductSheetState extends ConsumerState<_AddProductSheet> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _points = TextEditingController();
  final _visits = TextEditingController();
  String _type = 'product';
  int? _categoryId;
  final List<XFile> _images = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _desc, _price, _points, _visits]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 85);
      if (x != null) setState(() => _images.add(x));
    } catch (_) {
      if (mounted) showToast(context, 'Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}.', error: true);
    }
  }

  String? _selectedCategoryName(List<Map<String, dynamic>> cats) {
    for (final c in cats) {
      if (toInt(c['id']) == _categoryId) return toStr(c['name']);
    }
    return null;
  }

  Future<void> _pickCategory(List<Map<String, dynamic>> cats) async {
    final picked = await showAppSheet<Object>(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.sm), child: Text('Category', style: Theme.of(context).textTheme.headlineSmall)),
        ListTile(leading: const Icon(LucideIcons.circleOff, size: 20, color: AppColors.slate400), title: const Text('None'), trailing: _categoryId == null ? const Icon(LucideIcons.check, color: AppColors.blue) : null, onTap: () => Navigator.pop(context, 'none')),
        for (final c in cats)
          ListTile(leading: const Icon(LucideIcons.tag, size: 20), title: Text(toStr(c['name']) ?? ''), trailing: toInt(c['id']) == _categoryId ? const Icon(LucideIcons.check, color: AppColors.blue) : null, onTap: () => Navigator.pop(context, toInt(c['id']))),
        ListTile(leading: const Icon(LucideIcons.plus, size: 20, color: AppColors.blue), title: const Text('New category', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700)), onTap: () => Navigator.pop(context, 'new')),
        const SizedBox(height: Space.sm),
      ]),
    );
    if (picked == null) return;
    if (picked == 'new') return _addCategory();
    setState(() => _categoryId = picked == 'none' ? null : picked as int);
  }

  /// Creates (or re-uses) a category by name and selects it.
  Future<void> _useCategory(String name) async {
    try {
      final cat = await ref.read(merchantRepositoryProvider)!.createProductCategory(name);
      ref.invalidate(merchantProductCategoriesProvider);
      setState(() => _categoryId = toInt(cat['id']));
      Haptics.select();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Future<void> _addCategory() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('New category'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'e.g. Drinks')),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Add'))],
      ),
    );
    if (name == null || name.isEmpty) return;
    await _useCategory(name);
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(merchantRepositoryProvider)!.createProduct(
        name: _name.text.trim(),
        type: _type,
        description: _desc.text.trim(),
        categoryId: _categoryId,
        price: int.tryParse(_price.text) ?? 0,
        requiredPoints: int.tryParse(_points.text) ?? 0,
        requiredVisits: int.tryParse(_visits.text) ?? 0,
        images: [for (final x in _images) (filename: x.name, bytes: await x.readAsBytes())],
      );
      Haptics.success();
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = ref.watch(sessionProvider).value?.merchant;
    final theme = IndustryTheme.of(m?.category);
    final menu = ref.watch(merchantProductCategoriesProvider).value;
    final cats = menu?.categories ?? const [];
    final suggested = menu?.suggested ?? const [];
    final ok = _name.text.trim().isNotEmpty && _images.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Add to ${theme.itemsLabel.toLowerCase()}', style: t.headlineSmall)),
      Text('Give it a price to sell it at the counter, or points / ${theme.visitNounPlural} to make it a reward.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.lg),
      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: InlineError(error: ApiException(_error!))),
      SegmentedButton<String>(
        segments: const [ButtonSegment(value: 'product', label: Text('Product')), ButtonSegment(value: 'service', label: Text('Service')), ButtonSegment(value: 'gift', label: Text('Gift'))],
        selected: {_type},
        onSelectionChanged: (s) => setState(() => _type = s.first),
        style: SegmentedButton.styleFrom(selectedBackgroundColor: AppColors.slate900, selectedForegroundColor: Colors.white, side: const BorderSide(color: AppColors.hairline)),
      ),
      const SizedBox(height: Space.md),
      TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name'), onChanged: (_) => setState(() {})),
      const SizedBox(height: Space.md),
      Row(children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.md),
            onTap: () => _pickCategory(cats),
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Category', suffixIcon: Icon(LucideIcons.chevronDown, size: 18)),
              child: Text(_selectedCategoryName(cats) ?? 'None', style: TextStyle(fontSize: 16, color: _categoryId == null ? AppColors.slate500 : AppColors.slate900)),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        IconButton.filledTonal(onPressed: _addCategory, icon: const Icon(LucideIcons.plus, size: 18), tooltip: 'New category'),
      ]),
      if (suggested.isNotEmpty) ...[
        const SizedBox(height: Space.sm),
        Text('Suggested for ${theme.label.toLowerCase()}', style: t.labelSmall?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final name in suggested)
              ActionChip(
                avatar: Icon(LucideIcons.plus, size: 13, color: theme.accent),
                label: Text(name),
                labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: theme.accent),
                backgroundColor: theme.accentSoft,
                side: BorderSide(color: theme.accent.withValues(alpha: 0.25)),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                onPressed: () => _useCategory(name),
              ),
          ],
        ),
      ],
      const SizedBox(height: Space.md),
      TextField(controller: _price, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: 'Price (${m?.currency ?? '₹'})', helperText: 'Shown on the counter')),
      const SizedBox(height: Space.md),
      Row(children: [
        Expanded(child: TextField(controller: _points, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Points to redeem', helperText: 'Optional'))),
        const SizedBox(width: Space.sm),
        Expanded(child: TextField(controller: _visits, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: 'Free after ${theme.visitNounPlural}', helperText: 'Optional'))),
      ]),
      const SizedBox(height: Space.md),
      TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Description (optional)')),
      const SizedBox(height: Space.lg),
      Text('Photo', style: t.labelLarge?.copyWith(color: AppColors.slate600)),
      const SizedBox(height: Space.sm),
      SizedBox(
        height: 84,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (var i = 0; i < _images.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Stack(children: [
                ClipRRect(borderRadius: BorderRadius.circular(14), child: FutureBuilder<Uint8List>(future: _images[i].readAsBytes(), builder: (_, s) => s.hasData ? Image.memory(s.data!, width: 84, height: 84, fit: BoxFit.cover) : Container(width: 84, height: 84, color: AppColors.slate100))),
                Positioned(top: 4, right: 4, child: InkWell(onTap: () => setState(() => _images.removeAt(i)), child: Container(padding: const EdgeInsets.all(3), decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle), child: const Icon(LucideIcons.x, size: 12, color: Colors.white)))),
              ]),
            ),
          _PickTile(icon: LucideIcons.camera, label: 'Camera', onTap: () => _pickImage(ImageSource.camera)),
          const SizedBox(width: 8),
          _PickTile(icon: LucideIcons.layoutGrid, label: 'Gallery', onTap: () => _pickImage(ImageSource.gallery)),
        ]),
      ),
      if (_images.isEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('At least one photo is required (same as the web dashboard).', style: t.bodySmall?.copyWith(color: AppColors.slate400))),
      const SizedBox(height: Space.xl),
      GradientButton(label: 'Save item', loading: _busy, onPressed: ok ? _save : null),
    ]);
  }
}

class _PickTile extends StatelessWidget {
  const _PickTile({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 84,
        height: 84,
        decoration: BoxDecoration(border: Border.all(color: AppColors.slate300, style: BorderStyle.solid), borderRadius: BorderRadius.circular(14), color: AppColors.slate50),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, size: 20, color: AppColors.slate600), const SizedBox(height: 4), Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.slate600))]),
      ),
    );
  }
}
