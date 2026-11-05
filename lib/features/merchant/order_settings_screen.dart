import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/shop_order.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';

/// How the shop takes online orders: on/off, the title of the products tab on the
/// public page, accepting, payment and delivery. Per-item order types and the
/// payment account stay on the web dashboard (Orders > Settings).
class OrderSettingsScreen extends ConsumerStatefulWidget {
  const OrderSettingsScreen({super.key});
  @override
  ConsumerState<OrderSettingsScreen> createState() => _OrderSettingsScreenState();
}

class _OrderSettingsScreenState extends ConsumerState<OrderSettingsScreen> {
  final _tabLabel = TextEditingController();
  final _deliveryFee = TextEditingController();
  final _minOrder = TextEditingController();
  final _note = TextEditingController();
  OrderSettings? _saved;
  bool _enabled = false;
  bool _autoConfirm = false;
  bool _payAtShop = true;
  bool _payOnline = false;
  bool _pickup = true;
  bool _delivery = false;
  int _advance = 100;
  bool _saving = false;

  @override
  void dispose() {
    _tabLabel.dispose();
    _deliveryFee.dispose();
    _minOrder.dispose();
    _note.dispose();
    super.dispose();
  }

  static String _amount(double v) => v == 0 ? '' : (v % 1 == 0 ? v.toInt().toString() : v.toString());

  void _fill(OrderSettings s) {
    _saved = s;
    _enabled = s.enabled;
    _autoConfirm = s.autoConfirm;
    _payAtShop = s.payAtShop;
    _payOnline = s.payOnline && s.onlineAvailable;
    _pickup = s.pickupEnabled;
    _delivery = s.deliveryEnabled;
    _advance = s.advancePercent;
    _tabLabel.text = s.tabLabel ?? '';
    _deliveryFee.text = _amount(s.deliveryFee);
    _minOrder.text = _amount(s.minOrderAmount);
    _note.text = s.checkoutNote ?? '';
  }

  /// Only what differs from the server is sent.
  Map<String, dynamic> _changes(OrderSettings s) {
    final fee = double.tryParse(_deliveryFee.text.trim()) ?? 0;
    final min = double.tryParse(_minOrder.text.trim()) ?? 0;
    final label = _tabLabel.text.trim();
    final note = _note.text.trim();
    return {
      if (_enabled != s.enabled) 'enabled': _enabled,
      if (label != (s.tabLabel ?? '')) 'tab_label': label,
      if (_autoConfirm != s.autoConfirm) 'auto_confirm': _autoConfirm,
      if (_payAtShop != s.payAtShop) 'pay_at_shop': _payAtShop,
      if (_payOnline != (s.payOnline && s.onlineAvailable)) 'pay_online': _payOnline,
      if (_advance != s.advancePercent) 'advance_percent': _advance,
      if (_pickup != s.pickupEnabled) 'pickup_enabled': _pickup,
      if (_delivery != s.deliveryEnabled) 'delivery_enabled': _delivery,
      if (fee != s.deliveryFee) 'delivery_fee': fee,
      if (min != s.minOrderAmount) 'min_order_amount': min,
      if (note != (s.checkoutNote ?? '')) 'checkout_note': note,
    };
  }

  Future<void> _save() async {
    final s = _saved;
    if (s == null || _saving) return;
    final changes = _changes(s);
    if (changes.isEmpty) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _saving = true);
    try {
      final next = await ref.read(merchantRepositoryProvider)!.saveOrderSettings(changes);
      if (!mounted) return;
      setState(() => _fill(next));
      ref.invalidate(merchantOrderSettingsProvider);
      Haptics.success();
      showToast(context, next.enabled ? 'Saved. Customers can order from your page.' : 'Saved. Online orders are off.');
      Navigator.of(context).maybePop();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(merchantOrderSettingsProvider);
    // Fill the form once, from the first answer.
    if (_saved == null && settings.hasValue) _fill(settings.value!);
    final s = _saved;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Online orders')),
      bottomNavigationBar: s == null || !s.canManage
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.md),
                child: GradientButton(label: 'Save', loading: _saving, onPressed: _save),
              ),
            ),
      body: s == null
          ? (settings.hasError
              ? ErrorState(error: settings.error!, onRetry: () => ref.invalidate(merchantOrderSettingsProvider))
              : const SkeletonList(count: 4, height: 96))
          : ListView(
              padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xxl),
              children: [
                if (!s.canManage)
                  const Padding(
                    padding: EdgeInsets.only(bottom: Space.md),
                    child: InlineNote(icon: LucideIcons.lock, text: 'Only the shop owner can change these settings.'),
                  ),

                // On / off
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(children: [
                      SwitchListTile(
                        value: _enabled,
                        onChanged: s.canManage ? (v) => setState(() => _enabled = v) : null,
                        title: const Text('Take orders online', style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          s.itemsOrderable == 0
                              ? 'Add a product or a service with a price first.'
                              : '${s.itemsOrderable} of ${Fmt.plural(s.itemsTotal, 'item')} can be ordered from your page',
                          style: const TextStyle(color: AppColors.slate500, fontSize: 12),
                        ),
                      ),
                      SwitchListTile(
                        value: _autoConfirm,
                        onChanged: s.canManage ? (v) => setState(() => _autoConfirm = v) : null,
                        title: const Text('Accept automatically', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Off: every order waits for you to accept or decline it', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                      ),
                    ]),
                  ),
                ),

                // Tab title
                const SectionHeader(title: 'Tab title on your page', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.sm)),
                Text('The middle tab of your public page lists what you sell. Name it for your business.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                const SizedBox(height: Space.md),
                TextField(
                  controller: _tabLabel,
                  enabled: s.canManage,
                  maxLength: 24,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: 'Tab title', hintText: 'Automatic: ${s.autoTabLabel}', counterText: '', floatingLabelBehavior: FloatingLabelBehavior.always),
                ),
                const SizedBox(height: Space.sm),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final name in s.suggestions.take(11))
                    ChoiceChip(
                      label: Text(name),
                      selected: _tabLabel.text.trim().toLowerCase() == name.toLowerCase(),
                      onSelected: s.canManage ? (on) => setState(() => _tabLabel.text = on ? name : '') : null,
                    ),
                ]),

                // Payment
                const SectionHeader(title: 'Payment', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(children: [
                      SwitchListTile(
                        value: _payAtShop,
                        onChanged: s.canManage ? (v) => setState(() => _payAtShop = v || !_payOnline) : null,
                        title: const Text('Pay at the shop', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Cash, card or UPI when they collect or arrive', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                      ),
                      SwitchListTile(
                        value: _payOnline,
                        onChanged: s.canManage && s.onlineAvailable
                            ? (v) => setState(() {
                                  _payOnline = v;
                                  if (!v) _payAtShop = true;
                                })
                            : null,
                        title: const Text('Pay online', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          s.onlineAvailable ? 'UPI, cards and netbanking at checkout' : 'Needs rupee prices and a payment account. Set it up on the web dashboard.',
                          style: const TextStyle(color: AppColors.slate500, fontSize: 12),
                        ),
                      ),
                      if (_payOnline)
                        Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, Space.md),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Charged online when ordering', style: t.labelMedium?.copyWith(color: AppColors.slate600)),
                            const SizedBox(height: Space.sm),
                            Wrap(spacing: 8, children: [
                              for (final p in {25, 50, 100, _advance}.toList()..sort())
                                ChoiceChip(
                                  label: Text(p == 100 ? 'Full amount' : '$p% advance'),
                                  selected: _advance == p,
                                  onSelected: s.canManage ? (_) => setState(() => _advance = p) : null,
                                ),
                            ]),
                          ]),
                        ),
                    ]),
                  ),
                ),

                // Products
                const SectionHeader(title: 'Product orders', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(children: [
                      SwitchListTile(
                        value: _pickup,
                        onChanged: s.canManage ? (v) => setState(() => _pickup = v || !_delivery) : null,
                        title: const Text('Pickup at the shop', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      SwitchListTile(
                        value: _delivery,
                        onChanged: s.canManage
                            ? (v) => setState(() {
                                  _delivery = v;
                                  if (!v) _pickup = true;
                                })
                            : null,
                        title: const Text('Delivery', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Customers give an address at checkout', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
                        child: Row(children: [
                          if (_delivery) ...[
                            Expanded(child: _MoneyField(controller: _deliveryFee, label: 'Delivery fee', currency: s.currency, enabled: s.canManage)),
                            const SizedBox(width: Space.md),
                          ],
                          Expanded(child: _MoneyField(controller: _minOrder, label: 'Minimum order', currency: s.currency, enabled: s.canManage)),
                        ]),
                      ),
                    ]),
                  ),
                ),

                // Note
                const SizedBox(height: Space.xl),
                TextField(
                  controller: _note,
                  enabled: s.canManage,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Note at checkout (optional)', hintText: 'Orders after 8 PM are handled next morning', counterText: ''),
                ),

                // Web
                const SizedBox(height: Space.xl),
                SurfaceCard(
                  onTap: () => launchUrl(Uri.parse('${AppConfig.webBaseUrl}/owner/orders/settings'), mode: LaunchMode.externalApplication),
                  child: Row(children: [
                    const IconBox(LucideIcons.externalLink, size: 38),
                    const SizedBox(width: Space.md),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('More on the web dashboard', style: t.titleSmall),
                      Text('How each item is ordered (booking, class, stay, table…), questions to ask, and your own payment account.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                    ])),
                    const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                  ]),
                ),
              ],
            ),
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({required this.controller, required this.label, required this.currency, required this.enabled});
  final TextEditingController controller;
  final String label;
  final String currency;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?'))],
        decoration: InputDecoration(labelText: label, prefixText: '$currency ', hintText: '0'),
      );
}

/// A quiet one-line notice.
class InlineNote extends StatelessWidget {
  const InlineNote({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(Radii.md)),
        child: Row(children: [
          Icon(icon, size: 16, color: AppColors.blueDeep),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.slate700, fontSize: 12.5, fontWeight: FontWeight.w600))),
        ]),
      );
}
