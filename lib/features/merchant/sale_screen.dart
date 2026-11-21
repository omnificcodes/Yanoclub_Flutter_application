import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/desktop.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/loyalty.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'customers_screens.dart';
import 'held_sales.dart';
import 'industry.dart';
import 'merchant_providers.dart';
import 'payment_methods.dart';
import 'sale_fields_form.dart';

part 'sale_desk.dart';

/// New sale: bill (items or a typed amount) → customer → confirm → server result.
///
/// Integrity rules:
///  - One idempotency key per sale attempt, generated BEFORE the first submit
///    and reused on every retry, so a timeout can never double-credit.
///  - The preview is display-only; the points shown on the result screen are
///    whatever /api/store-purchase returned.
///  - "Sale recorded" is only shown after a confirmed 2xx. A network failure
///    says the outcome is unknown and offers Retry with the same key.
///  - Tax comes from the business setting (one rate or named components); the
///    bill total including tax is what earns points, exactly like the web POS.
///  - Extras chosen for the sale (stamp, cashback, voucher) run one by one
///    AFTER the sale is confirmed, through their own existing endpoints, and
///    each reports its own result; a failed extra never undoes the sale.
class NewSaleScreen extends ConsumerStatefulWidget {
  const NewSaleScreen({super.key, this.customerId, this.desk = false});
  final int? customerId;

  /// Desktop billing desk: the same sale, laid out as one screen (items on the left, the live
  /// bill on the right) instead of the phone's steps. Lives in the POS tab, so it has no app bar.
  final bool desk;
  @override
  ConsumerState<NewSaleScreen> createState() => _NewSaleScreenState();
}

enum _Stage { bill, customer, confirm, done }

enum _BillMode { items, amount }

/// Outcome of one extra (stamp / cashback / voucher) run after the sale.
class _ExtraResult {
  const _ExtraResult({required this.kind, required this.label, required this.ok, required this.message});
  final String kind;
  final String label;
  final bool ok;
  final String message;
}

class _NewSaleScreenState extends ConsumerState<NewSaleScreen> {
  _Stage _stage = _Stage.bill;
  _BillMode _mode = _BillMode.items;
  String _amountText = '';
  final List<BillLine> _lines = [];
  PosCustomer? _customer;
  RewardPreview? _preview;
  bool _previewLoading = false;
  final _previewDebounce = Debouncer(delay: const Duration(milliseconds: 250));
  String? _idempotencyKey;
  bool _submitting = false;
  SaleResult? _result;
  ApiException? _error;
  int? _staffId;

  // Extras chosen for this sale.
  Map<String, dynamic>? _stampCard;
  Map<String, dynamic>? _cashback;
  Map<String, dynamic>? _voucher;
  final List<_ExtraResult> _extraResults = [];
  bool _extrasRunning = false;

  // Industry sale fields (vehicle number for car wash…), keyed by SaleField.key.
  final Map<String, String> _saleFieldValues = {};
  bool _showSaleFieldErrors = false;
  List<SaleField> get _saleFields => _catalog?.saleFields ?? const [];

  // How the sale is paid. Null until the cashier taps: the server's default (Cash) applies.
  String? _paymentPick;
  List<PaymentOption> get _paymentOptions => _catalog?.paymentMethods ?? const [];
  String? get _payment => _paymentOptions.isEmpty ? null : (_paymentOptions.any((o) => o.key == _paymentPick) ? _paymentPick : _catalog?.initialPayment);

  // ── Bill maths ───────────────────────────────────────────────────────────
  Catalog? get _catalog => ref.read(merchantCatalogProvider).value;
  /// The items picked, or the amount typed, before any extra charge.
  double get _baseSubtotal => _mode == _BillMode.items ? _lines.fold(0.0, (s, l) => s + l.total) : (double.tryParse(_amountText) ?? 0);

  // Extra charges added on the confirm step: a title and an amount each ("Engine wash 150").
  // They are lines of the bill like any other: taxed with it, stored with it, and they earn points.
  final List<BillLine> _extras = [];
  double get _extrasTotal => _extras.fold(0.0, (s, l) => s + l.total);
  double get _subtotal => double.parse((_baseSubtotal + _extrasTotal).toStringAsFixed(2));
  List<TaxLine> get _taxLines => _mode == _BillMode.items ? (_catalog?.effectiveTaxLines ?? const []) : const [];
  List<(TaxLine, double)> get _taxBreakdown => [for (final l in _taxLines) (l, double.parse((_subtotal * l.percent / 100).toStringAsFixed(2)))];
  double get _taxAmount => double.parse(_taxBreakdown.fold(0.0, (s, e) => s + e.$2).toStringAsFixed(2));
  /// The bill before any discount.
  double get _gross => double.parse((_subtotal + _taxAmount).toStringAsFixed(2));

  // Discount given at the counter (bill 550, customer pays 500). Never more than leaves 1 to pay.
  double _discountPick = 0;
  bool get _discountEnabled => _catalog?.discountEnabled ?? false;
  double get _discount => !_discountEnabled || _gross < 2 ? 0 : _discountPick.clamp(0, _gross - 1).toDouble();

  /// What the customer pays: the amount recorded for the sale, and what earns points.
  double get _total => double.parse((_gross - _discount).toStringAsFixed(2));
  bool get _billOk => _total >= 1;
  bool get _billStarted => _mode == _BillMode.items ? _lines.isNotEmpty : _baseSubtotal > 0;

  /// The bill's own lines. A typed amount has none, until an extra is added: then the amount
  /// becomes a line too, so the bill still adds up when it is read later.
  List<BillLine> get _baseLines => _mode == _BillMode.items
      ? List.unmodifiable(_lines)
      : (_extras.isEmpty || _baseSubtotal <= 0 ? const [] : [BillLine(name: 'Bill amount', price: _baseSubtotal, qty: 1)]);
  List<BillLine> get _itemsForSubmit => [..._baseLines, ..._extras];

  _BillSummary get _summary => _BillSummary(subtotal: _subtotal, taxBreakdown: _taxBreakdown, taxAmount: _taxAmount, total: _total, lines: _baseLines, extras: List.unmodifiable(_extras), discount: _discount);

  /// Add an extra charge, or change / remove the one at [index].
  Future<void> _editExtra([int? index]) async {
    final currency = ref.read(sessionProvider).value?.merchant?.currency ?? '₹';
    final current = index == null ? null : _extras[index];
    final result = await showAppSheet<_ExtraEdit>(context, child: _ExtraSheet(currency: currency, current: current));
    if (result == null || !mounted) return;
    setState(() {
      if (result.remove) {
        if (index != null) _extras.removeAt(index);
      } else if (index == null) {
        _extras.add(result.line!);
      } else {
        _extras[index] = result.line!;
      }
    });
    _refreshPreview();
  }

  // ── Bills on hold ────────────────────────────────────────────────────────
  // Bumped whenever the bill is replaced from outside the inputs (resume, hold), so the
  // amount field and the sale fields rebuild with the new values.
  int _billEpoch = 0;

  /// What a held bill comes to with today's tax rate.
  double _heldTotal(HeldSale h) {
    final taxPercent = h.itemsMode ? (_catalog?.effectiveTaxLines ?? const <TaxLine>[]).fold<double>(0.0, (s, l) => s + l.percent) : 0.0;
    final gross = h.subtotal + h.subtotal * taxPercent / 100;
    return double.parse((gross - h.discount.clamp(0, gross)).toStringAsFixed(2));
  }

  HeldSale _snapshot() => HeldSale(
        id: const Uuid().v4(),
        heldAt: DateTime.now(),
        itemsMode: _mode == _BillMode.items,
        amountText: _amountText,
        lines: List.of(_lines),
        extras: List.of(_extras),
        customer: _customer,
        saleFields: {for (final e in _saleFieldValues.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()},
        discount: _discount,
        payment: _paymentPick,
        staffId: _staffId,
        idempotencyKey: _idempotencyKey,
      );

  /// Park the current bill and start a clean one for the next customer.
  void _hold() {
    if (!_billStarted || _submitting) return;
    if (!ref.read(heldSalesProvider.notifier).hold(_snapshot())) {
      showToast(context, 'You already have ${HeldSales.maxHeld} bills on hold. Finish or remove one first.', error: true);
      return;
    }
    Haptics.select();
    // No toast: it would sit on the Next button. The "bills on hold" bar that appears is the confirmation.
    _reset();
  }

  Future<void> _openHeld() async {
    final currency = ref.read(sessionProvider).value?.merchant?.currency ?? '₹';
    final picked = await showAppSheet<HeldSale>(context, child: HeldSalesSheet(currency: currency, totalOf: _heldTotal));
    if (picked == null || !mounted) return;
    _resume(picked);
  }

  /// Bring a held bill back as the current one.
  void _resume(HeldSale picked) {
    if (_submitting) return;
    // The bill being built is not lost: it takes the resumed one's place on hold.
    final current = _billStarted ? _snapshot() : null;
    final held = ref.read(heldSalesProvider.notifier);
    held.remove(picked.id);
    if (current != null) held.hold(current);
    setState(() {
      _mode = picked.itemsMode ? _BillMode.items : _BillMode.amount;
      _amountText = picked.amountText;
      _lines
        ..clear()
        ..addAll(picked.lines);
      _extras
        ..clear()
        ..addAll(picked.extras);
      _customer = picked.customer;
      _saleFieldValues
        ..clear()
        ..addAll(picked.saleFields);
      _discountPick = picked.discount;
      _paymentPick = picked.payment;
      _staffId = picked.staffId;
      _idempotencyKey = picked.idempotencyKey;
      _stampCard = null;
      _cashback = null;
      _voucher = null;
      _error = null;
      _result = null;
      _extraResults.clear();
      _showSaleFieldErrors = false;
      _stage = _Stage.bill;
      _billEpoch++;
    });
    _refreshPreview();
  }

  Future<void> _editDiscount() async {
    final currency = ref.read(sessionProvider).value?.merchant?.currency ?? '₹';
    final picked = await showAppSheet<double>(context, child: _DiscountSheet(currency: currency, gross: _gross, current: _discount));
    if (picked == null || !mounted) return;
    setState(() => _discountPick = picked);
    _refreshPreview();
  }

  @override
  void initState() {
    super.initState();
    if (widget.desk) HardwareKeyboard.instance.addHandler(_onDeskKey);
    if (widget.customerId != null) {
      final recent = ref.read(recentCustomersProvider).where((c) => c.id == widget.customerId).firstOrNull;
      if (recent != null) {
        _customer = recent;
      } else {
        _loadCustomer(widget.customerId!);
      }
    }
  }

  /// Opened by a link (a customer page reached directly, a notification) with a
  /// customer the counter has not touched this session: fetch them so the sale
  /// does not silently start without a customer.
  Future<void> _loadCustomer(int id) async {
    final repo = ref.read(merchantRepositoryProvider);
    if (repo == null) return;
    try {
      final c = (await repo.customerSummary(id)).asPosCustomer;
      if (!mounted || _customer != null) return;
      ref.read(recentCustomersProvider.notifier).push(c);
      setState(() => _customer = c);
      _refreshPreview();
    } on ApiException {
      // Not this shop's customer or offline: the cashier picks one on the next step.
    }
  }

  @override
  void dispose() {
    if (widget.desk) HardwareKeyboard.instance.removeHandler(_onDeskKey);
    _previewDebounce.dispose();
    _deskSearchFocus.dispose();
    super.dispose();
  }

  void _refreshPreview() {
    setState(() => _preview = null);
    if (!_billOk || (_customer?.isGuest ?? false)) {
      _previewDebounce.cancel();
      _previewLoading = false;
      return;
    }
    setState(() => _previewLoading = true);
    final want = _total;
    _previewDebounce(() async {
      try {
        final p = await ref.read(merchantRepositoryProvider)!.preview(want);
        if (mounted && want == _total) setState(() => _preview = p);
      } catch (_) {
      } finally {
        if (mounted) setState(() => _previewLoading = false);
      }
    });
  }

  void _onAmountChanged(String v) {
    _amountText = v;
    _refreshPreview();
  }

  void _addItem(CatalogItem item) {
    Haptics.select();
    final i = _lines.indexWhere((l) => l.itemId == item.id);
    setState(() {
      if (i >= 0) {
        _lines[i] = _lines[i].copyWith(qty: _lines[i].qty + 1);
      } else {
        _lines.add(BillLine(itemId: item.id, name: item.name, price: item.price, qty: 1));
      }
    });
    _refreshPreview();
  }

  void _setQty(int index, int qty) {
    setState(() {
      if (qty <= 0) {
        _lines.removeAt(index);
      } else {
        _lines[index] = _lines[index].copyWith(qty: qty.clamp(1, 999));
      }
    });
    _refreshPreview();
  }

  Future<void> _addCustomLine() async {
    final name = TextEditingController();
    final price = TextEditingController();
    final line = await showAppSheet<BillLine>(
      context,
      child: StatefulBuilder(builder: (ctx, setS) {
        final p = double.tryParse(price.text);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.md), child: Text('Add a custom line', style: Theme.of(ctx).textTheme.headlineSmall)),
          TextField(controller: name, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Item'), onChanged: (_) => setS(() {})),
          const SizedBox(height: Space.md),
          TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?$'))], decoration: const InputDecoration(labelText: 'Price'), onChanged: (_) => setS(() {})),
          const SizedBox(height: Space.xl),
          GradientButton(label: 'Add to bill', onPressed: name.text.trim().isNotEmpty && p != null && p > 0 ? () => Navigator.pop(ctx, BillLine(name: name.text.trim(), price: p, qty: 1)) : null),
        ]);
      }),
    );
    if (line != null) {
      setState(() => _lines.add(line));
      _refreshPreview();
    }
  }

  void _next() => setState(() => _stage = _customer == null ? _Stage.customer : _Stage.confirm);

  Future<void> _pickCustomer() async {
    final c = await showAppSheet<PosCustomer>(context, child: const CustomerLookupSheet(allowGuest: true));
    if (c != null) _useCustomer(c);
  }

  /// Walk-in: bill only. No customer is linked, so no points, stamps, cashback, vouchers or messages.
  void _useGuest() => _useCustomer(PosCustomer.guest);

  void _useCustomer(PosCustomer c) {
    if (!c.isGuest) ref.read(recentCustomersProvider.notifier).push(c);
    setState(() {
      _customer = c;
      _stampCard = null; // eligible cards differ per customer; never carry a pick over
      _cashback = null;
      _voucher = null;
      _stage = _Stage.confirm;
    });
    _refreshPreview(); // a guest earns nothing: the estimate goes away
  }

  Future<void> _scanCustomer() async {
    final c = await context.push<PosCustomer>('/merchant/scan?return=1');
    if (c != null && mounted) {
      ref.read(recentCustomersProvider.notifier).push(c);
      setState(() {
        _customer = c;
        _stampCard = null;
        _stage = _Stage.confirm;
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting || _customer == null || !_billOk) return;
    final missing = SaleFieldsForm.missing(_saleFields, _saleFieldValues);
    if (missing.isNotEmpty) {
      setState(() => _showSaleFieldErrors = true);
      showToast(context, 'Enter ${missing.first.label.toLowerCase()} to continue.', error: true);
      return;
    }
    _idempotencyKey ??= const Uuid().v4();
    setState(() { _submitting = true; _error = null; });
    try {
      if (_customer!.isGuest) {
        final g = await ref.read(merchantRepositoryProvider)!.recordGuestSale(
          amount: _total,
          idempotencyKey: _idempotencyKey!,
          items: _itemsForSubmit,
          subtotal: _subtotal,
          taxAmount: _taxAmount,
          taxBreakdown: _itemsForSubmit.isEmpty || _taxBreakdown.isEmpty ? null : _taxBreakdown.map((e) => '${e.$1.name} ${e.$1.percentLabel} ${Fmt.money(e.$2, currency: _catalog?.currency ?? '₹')}').join(' · '),
          extraFields: Map.of(_saleFieldValues),
          paymentMethod: _payment,
          discountAmount: _discount > 0 ? _discount : null,
        );
        Haptics.success();
        ref.invalidate(merchantTransactionsProvider);
        ref.invalidate(merchantDashboardProvider);
        setState(() {
          _result = SaleResult(purchaseId: g.sale.id, pointsEarned: 0, duplicate: g.duplicate, message: g.message, amount: g.sale.amount, serverStamps: true);
          _stage = _Stage.done;
        });
        return;
      }
      final r = await ref.read(merchantRepositoryProvider)!.recordSale(
        customerId: _customer!.id,
        extraFields: Map.of(_saleFieldValues),
        paymentMethod: _payment,
        discountAmount: _discount > 0 ? _discount : null,
        // The owner's on-screen pick is the only card stamped (none when nothing is picked).
        stampSelection: true,
        stampCardId: _stampCard == null ? null : toInt(_stampCard!['id']),
        amount: _total,
        idempotencyKey: _idempotencyKey!,
        staffId: _staffId,
        items: _itemsForSubmit,
        subtotal: _subtotal,
        taxAmount: _taxAmount,
        taxPercent: _itemsForSubmit.isEmpty || _taxLines.isEmpty ? null : _taxLines.fold<double>(0.0, (s, l) => s + l.percent),
        taxBreakdown: _itemsForSubmit.isEmpty || _taxBreakdown.isEmpty ? null : _taxBreakdown.map((e) => '${e.$1.name} ${e.$1.percentLabel} ${Fmt.money(e.$2, currency: _catalog?.currency ?? '₹')}').join(' · '),
      );
      Haptics.success();
      refreshAfterSale(ref, _customer!.id);
      setState(() {
        _result = r;
        _stage = _Stage.done;
      });
      unawaited(_runExtras());
    } on ApiException catch (e) {
      Haptics.medium();
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Each extra runs through its own existing endpoint; results are shown one by one.
  Future<void> _runExtras({String? only}) async {
    final customer = _customer;
    if (customer == null || customer.isGuest) return;
    final repo = ref.read(merchantRepositoryProvider);
    if (repo == null) return; // signed out meanwhile
    setState(() {
      _extrasRunning = true;
      if (only == null) {
        _extraResults.clear();
      } else {
        _extraResults.removeWhere((r) => r.kind == only);
      }
    });

    Future<void> run(String kind, String label, Future<String> Function() fn) async {
      if (only != null && only != kind) return;
      try {
        final msg = await fn();
        if (mounted) setState(() => _extraResults.add(_ExtraResult(kind: kind, label: label, ok: true, message: msg)));
      } on ApiException catch (e) {
        if (mounted) setState(() => _extraResults.add(_ExtraResult(kind: kind, label: label, ok: false, message: e.isNetwork ? 'Could not reach the server. Tap retry.' : e.message)));
      }
    }

    // The server stamps the picked card as part of the sale; report what it did.
    final result = _result;
    final picked = _stampCard;
    if (result != null && result.serverStamps) {
      if (only == null || only == 'stamp') {
        final done = result.stampCards;
        for (final a in done) {
          setState(() => _extraResults.add(_ExtraResult(kind: 'stamp', label: 'Stamp on ${a.name}', ok: true, message: a.message)));
        }
        if (picked != null && done.isEmpty) {
          setState(() => _extraResults.add(_ExtraResult(kind: 'stamp', label: 'Stamp on ${picked['name']}', ok: false, message: 'No stamp added: this card is complete or no longer active.')));
        }
      }
    } else if (picked != null) {
      // Older server without stamping on sale: mark the picked card the old way.
      final card = picked;
      await run('stamp', 'Stamp on ${card['name']}', () async {
        final cards = await repo.customerStampCards(customer.id);
        final current = cards.where((c) => c.stampCardId == toInt(card['id'])).firstOrNull;
        if (current != null && current.isComplete) return 'Card already complete (${current.filledStamps}/${current.totalStamps}) — redeem it from the customer page.';
        final r = await repo.markStamp(customerId: customer.id, stampCardId: toInt(card['id']), count: (current?.filledStamps ?? 0) + 1);
        return toBool(r['completed']) ? 'Card complete! Reward is ready.' : 'Stamp ${r['filled_stamps']} of ${card['total_stamps']} added';
      });
    }
    if (_cashback != null) {
      final cb = _cashback!;
      await run('cashback', '${Fmt.money(toDouble(cb['value']), currency: toStr(cb['currency']) ?? '₹')} cashback', () => repo.assignCashback(customerId: customer.id, cashbackId: toInt(cb['id'])));
    }
    if (_voucher != null) {
      final v = _voucher!;
      await run('voucher', toStr(v['title']) ?? 'Voucher', () => repo.assignVoucherAtCounter(voucherId: toInt(v['id']), customerId: customer.id));
    }
    if (mounted) {
      setState(() => _extrasRunning = false);
      refreshAfterSale(ref, customer.id);
    }
  }

  // ── Desktop billing desk ─────────────────────────────────────────────────
  final _deskSearchFocus = FocusNode(debugLabel: 'desk item search');

  Widget _buildDesk(BuildContext context, String currency, AsyncValue<Catalog> catalog, _BillSummary summary) {
    final customer = _customer;
    final held = ref.watch(heldSalesProvider);
    final done = _stage == _Stage.done && _result != null && customer != null;
    final itemsMode = _mode == _BillMode.items;
    // What still stops the sale, said on the button itself.
    final blocked = !_billOk ? (itemsMode ? 'Add items to the bill' : 'Enter the bill amount') : (customer == null ? 'Add the customer' : null);

    final panel = done
        ? _DoneStage(
            currency: currency,
            summary: summary,
            customer: customer,
            result: _result!,
            extras: _extraResults,
            extrasPending: _extrasRunning,
            extrasExpected: [if (_stampCard != null || (_result?.stampCards.isNotEmpty ?? false)) 'stamp', if (_cashback != null) 'cashback', if (_voucher != null) 'voucher'],
            onRetryExtra: (kind) => _runExtras(only: kind),
            onAnother: _reset,
            payment: _paymentOptions.where((o) => o.key == _payment).firstOrNull,
            onOpenCustomer: () => context.push('/merchant/customers/${customer.id}'),
          )
        : _ConfirmStage(
            currency: currency,
            summary: summary,
            customer: customer,
            preview: _preview,
            error: _error,
            submitting: _submitting,
            onSubmit: _submit,
            onChangeCustomer: _pickCustomer,
            onScanCustomer: _scanCustomer,
            onGuest: _useGuest,
            staffId: _staffId,
            onStaff: (id) => setState(() => _staffId = id),
            stampCard: _stampCard,
            cashback: _cashback,
            voucher: _voucher,
            onStampCard: (v) => setState(() => _stampCard = v),
            onCashback: (v) => setState(() => _cashback = v),
            onVoucher: (v) => setState(() => _voucher = v),
            saleFieldValues: _saleFieldValues,
            showSaleFieldErrors: _showSaleFieldErrors,
            onSaleField: (k, v) => setState(() => _saleFieldValues[k] = v),
            paymentOptions: _paymentOptions,
            payment: _payment,
            onPayment: (k) => setState(() => _paymentPick = k),
            onDiscount: _discountEnabled && _gross >= 2 ? _editDiscount : null,
            onExtra: _editExtra,
            onQty: itemsMode ? _setQty : null,
            blockedLabel: blocked,
            blockedAction: _billOk && customer == null ? _pickCustomer : null,
            desk: true,
          );

    return ColoredBox(
          color: kDeskBackground,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            // While another tab is in front this tab is kept alive in a narrower column:
            // the desk keeps its own minimum width there instead of squeezing.
            child: LayoutBuilder(builder: (context, box) {
              final width = box.maxWidth < 1020 ? 1020.0 : box.maxWidth;
              // The bill panel grows with the window (two fifths, 440–720px): a wide screen should show the
              // whole bill without scrolling rather than leave the space beside the catalogue empty.
              final panelWidth = (width * 0.40).clamp(440.0, 720.0);
              return OverflowBox(alignment: Alignment.topLeft, minWidth: width, maxWidth: width, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: _DeskItems(
                  key: ValueKey('desk-items-$_billEpoch'),
                  currency: currency,
                  mode: _mode,
                  onMode: (mode) {
                    setState(() => _mode = mode);
                    _refreshPreview();
                  },
                  catalog: catalog,
                  lines: _lines,
                  onAdd: _addItem,
                  onQty: _setQty,
                  onCustomLine: _addCustomLine,
                  onClear: _lines.isEmpty ? null : () { setState(_lines.clear); _refreshPreview(); },
                  amountText: _amountText,
                  onAmountChanged: _onAmountChanged,
                  onRetryCatalog: () => ref.invalidate(merchantCatalogProvider),
                  searchFocus: _deskSearchFocus,
                  locked: done,
                ),
              ),
              const SizedBox(width: 20),
              SizedBox(
                width: panelWidth,
                child: _DeskBillPanel(
                  title: done ? 'Sale recorded' : 'Current bill',
                  currency: currency,
                  held: held,
                  heldTotal: _heldTotal,
                  onResume: done ? null : _resume,
                  onRemoveHeld: (h) => ref.read(heldSalesProvider.notifier).remove(h.id),
                  onHold: !done && _billStarted && !_submitting ? _hold : null,
                  child: panel,
                ),
              ),
            ]));
            }),
          ),
    );
  }

  /// F2 customer, F3 search, F4 hold, Ctrl+Enter confirm. Listened for on the keyboard itself
  /// (not through the focus tree) so they work whatever was clicked last, but only while the
  /// desk is what the cashier is looking at: its tab in front and nothing opened over it.
  bool _onDeskKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (!TickerMode.of(context) || Navigator.of(context, rootNavigator: true).canPop()) return false;
    final key = event.logicalKey;
    final done = _stage == _Stage.done;
    if (key == LogicalKeyboardKey.f2) {
      if (!done) _pickCustomer();
      return true;
    }
    if (key == LogicalKeyboardKey.f3) {
      _deskSearchFocus.requestFocus();
      return true;
    }
    if (key == LogicalKeyboardKey.f4) {
      if (!done) _hold();
      return true;
    }
    if ((key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) && HardwareKeyboard.instance.isControlPressed) {
      if (!done && _billOk && _customer != null) _submit();
      return true;
    }
    return false;
  }

  void _reset() => setState(() {
        _stage = _Stage.bill;
        _amountText = '';
        _lines.clear();
        _preview = null;
        _customer = null;
        _result = null;
        _idempotencyKey = null;
        _error = null;
        _stampCard = null;
        _cashback = null;
        _voucher = null;
        _extraResults.clear();
        _saleFieldValues.clear();
        _showSaleFieldErrors = false;
        _paymentPick = null; // every new sale starts on the default again
        _discountPick = 0;
        _extras.clear();
        _billEpoch++;
      });

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(sessionProvider).value?.merchant;
    final currency = m?.currency ?? '₹';
    final catalog = ref.watch(merchantCatalogProvider);
    final summary = _summary;
    final heldCount = ref.watch(heldSalesProvider).length;

    if (widget.desk) return _buildDesk(context, currency, catalog, summary);

    return PopScope(
      canPop: _stage == _Stage.bill || _stage == _Stage.done,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() => _stage = _stage == _Stage.confirm ? (_customer == null ? _Stage.customer : _Stage.bill) : _Stage.bill);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          scrolledUnderElevation: 0,
          title: Text(switch (_stage) { _Stage.bill => 'New sale', _Stage.customer => 'Who is paying?', _Stage.confirm => 'Confirm sale', _Stage.done => 'Sale recorded' }),
          leading: IconButton(
            icon: Icon(_stage == _Stage.bill || _stage == _Stage.done ? LucideIcons.x : LucideIcons.arrowLeft),
            onPressed: () => _stage == _Stage.bill || _stage == _Stage.done ? context.pop() : setState(() => _stage = _Stage.bill),
          ),
          actions: [
            // Bills on hold: park this one for a customer who stepped away, or pick one back up.
            if ((_stage == _Stage.bill || _stage == _Stage.confirm) && _billStarted)
              TextButton.icon(
                key: const ValueKey('hold-bill'),
                onPressed: _submitting ? null : _hold,
                style: TextButton.styleFrom(foregroundColor: AppColors.slate700, padding: const EdgeInsets.symmetric(horizontal: 10), shape: const StadiumBorder()),
                icon: const Icon(LucideIcons.pause, size: 15),
                label: const Text('Hold'),
              ),
            if (_stage == _Stage.bill && _mode == _BillMode.items && _lines.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: Space.sm),
                child: IconButton(
                  tooltip: 'Clear the bill',
                  onPressed: () { setState(_lines.clear); _refreshPreview(); },
                  icon: const Icon(LucideIcons.eraser, size: 18, color: AppColors.slate600),
                ),
              ),
          ],
        ),
        body: Column(children: [
          // Bills waiting for their customer: one tap to pick one back up.
          if (_stage == _Stage.bill && heldCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.sm),
              child: Material(
                color: AppColors.infoSoft,
                borderRadius: BorderRadius.circular(Radii.md),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey('held-bills'),
                  onTap: _openHeld,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 10),
                    child: Row(children: [
                      const Icon(LucideIcons.pause, size: 16, color: AppColors.blueDeep),
                      const SizedBox(width: 10),
                      Expanded(child: Text('${Fmt.plural(heldCount, 'bill')} on hold', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.blueDeep))),
                      const Text('View', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.blueDeep)),
                      const SizedBox(width: 2),
                      const Icon(LucideIcons.chevronRight, size: 16, color: AppColors.blueDeep),
                    ]),
                  ),
                ),
              ),
            ),
          Expanded(child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(
            key: ValueKey('${_stage.name}-$_billEpoch'),
            child: switch (_stage) {
              _Stage.bill => _BillStage(
                  currency: currency,
                  mode: _mode,
                  onMode: (mode) {
                    setState(() => _mode = mode);
                    _refreshPreview();
                  },
                  catalog: catalog,
                  lines: _lines,
                  onAdd: _addItem,
                  onQty: _setQty,
                  onCustomLine: _addCustomLine,
                  amountText: _amountText,
                  onAmountChanged: _onAmountChanged,
                  summary: summary,
                  preview: _preview,
                  previewLoading: _previewLoading,
                  customer: _customer,
                  onChangeCustomer: _pickCustomer,
                  onNext: _billOk ? _next : null,
                  onRetryCatalog: () => ref.invalidate(merchantCatalogProvider),
                ),
              _Stage.customer => _CustomerStage(onPick: _pickCustomer, onScan: _scanCustomer, onGuest: _useGuest),
              _Stage.confirm => _ConfirmStage(
                  currency: currency,
                  summary: summary,
                  customer: _customer!,
                  preview: _preview,
                  error: _error,
                  submitting: _submitting,
                  onSubmit: _submit,
                  onChangeCustomer: _pickCustomer,
                  staffId: _staffId,
                  onStaff: (id) => setState(() => _staffId = id),
                  stampCard: _stampCard,
                  cashback: _cashback,
                  voucher: _voucher,
                  onStampCard: (v) => setState(() => _stampCard = v),
                  onCashback: (v) => setState(() => _cashback = v),
                  onVoucher: (v) => setState(() => _voucher = v),
                  saleFieldValues: _saleFieldValues,
                  showSaleFieldErrors: _showSaleFieldErrors,
                  onSaleField: (k, v) => setState(() => _saleFieldValues[k] = v),
                  paymentOptions: _paymentOptions,
                  payment: _payment,
                  onPayment: (k) => setState(() => _paymentPick = k),
                  onDiscount: _discountEnabled && _gross >= 2 ? _editDiscount : null,
                  onExtra: _editExtra,
                ),
              _Stage.done => _DoneStage(
                  currency: currency,
                  summary: summary,
                  customer: _customer!,
                  result: _result!,
                  extras: _extraResults,
                  extrasPending: _extrasRunning,
                  extrasExpected: [if (_stampCard != null || (_result?.stampCards.isNotEmpty ?? false)) 'stamp', if (_cashback != null) 'cashback', if (_voucher != null) 'voucher'],
                  onRetryExtra: (kind) => _runExtras(only: kind),
                  onAnother: _reset,
                  payment: _paymentOptions.where((o) => o.key == _payment).firstOrNull,
                ),
            },
          ),
        )),
        ]),
      ),
    );
  }
}

/// Immutable snapshot of the bill for the confirm and result screens.
class _BillSummary {
  const _BillSummary({required this.subtotal, required this.taxBreakdown, required this.taxAmount, required this.total, required this.lines, this.extras = const [], this.discount = 0});

  /// Extra charges added on the confirm step; already inside [subtotal] and [total].
  final List<BillLine> extras;
  double get extrasTotal => extras.fold(0.0, (s, l) => s + l.total);

  /// Discount given at the counter; [total] is already after it.
  final double discount;
  bool get hasDiscount => discount > 0;

  /// The bill before the discount.
  double get gross => double.parse((total + discount).toStringAsFixed(2));
  final double subtotal;
  final List<(TaxLine, double)> taxBreakdown;
  final double taxAmount;
  final double total;
  final List<BillLine> lines;
  bool get hasTax => taxBreakdown.isNotEmpty && lines.isNotEmpty;

  /// Something to list above the total (items, or a typed amount with extras).
  bool get hasLines => lines.isNotEmpty || extras.isNotEmpty;
}

// ── Bill stage ───────────────────────────────────────────────────────────────

class _BillStage extends StatefulWidget {
  const _BillStage({
    required this.currency,
    required this.mode,
    required this.onMode,
    required this.catalog,
    required this.lines,
    required this.onAdd,
    required this.onQty,
    required this.onCustomLine,
    required this.amountText,
    required this.onAmountChanged,
    required this.summary,
    required this.preview,
    required this.previewLoading,
    required this.customer,
    required this.onChangeCustomer,
    required this.onNext,
    required this.onRetryCatalog,
  });

  final String currency;
  final _BillMode mode;
  final ValueChanged<_BillMode> onMode;
  final AsyncValue<Catalog> catalog;
  final List<BillLine> lines;
  final ValueChanged<CatalogItem> onAdd;
  final void Function(int index, int qty) onQty;
  final VoidCallback onCustomLine;
  final String amountText;
  final ValueChanged<String> onAmountChanged;
  final _BillSummary summary;
  final RewardPreview? preview;
  final bool previewLoading;
  final PosCustomer? customer;
  final VoidCallback onChangeCustomer;
  final VoidCallback? onNext;
  final VoidCallback onRetryCatalog;

  @override
  State<_BillStage> createState() => _BillStageState();
}

class _BillStageState extends State<_BillStage> {
  int _category = 0;
  String _search = '';
  late final _amountCtrl = TextEditingController(text: widget.amountText);
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _amountCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final catalogEmpty = widget.catalog.value?.isEmpty ?? false;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, Space.md),
          child: Column(children: [
            if (widget.customer != null) ...[_CustomerStrip(customer: widget.customer!, onChange: widget.onChangeCustomer), const SizedBox(height: Space.md)],
            _ModeSwitch(mode: widget.mode, onChanged: widget.onMode),
          ]),
        ),
        Expanded(
          child: widget.mode == _BillMode.amount
              ? _AmountEntry(currency: widget.currency, controller: _amountCtrl, onChanged: widget.onAmountChanged, onSubmit: widget.onNext)
              : widget.catalog.when(
                  loading: () => const SkeletonList(count: 4, height: 64),
                  error: (e, _) => Padding(padding: const EdgeInsets.all(Space.page), child: Column(children: [
                    Text('Could not load your items.', style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
                    TextButton(onPressed: widget.onRetryCatalog, child: const Text('Retry')),
                    OutlinedButton(onPressed: () => widget.onMode(_BillMode.amount), child: const Text('Enter the amount instead')),
                  ])),
                  data: (c) => catalogEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(Space.page),
                          child: Column(children: [
                            const SizedBox(height: Space.lg),
                            const IconBox(LucideIcons.packageOpen, size: 56, color: AppColors.blueDeep),
                            const SizedBox(height: Space.md),
                            Text('No products or services yet', style: t.titleMedium),
                            const SizedBox(height: 4),
                            Text('Add them under Products & Services in the web dashboard, or just type the bill amount.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                            const SizedBox(height: Space.lg),
                            OutlinedButton.icon(onPressed: () => widget.onMode(_BillMode.amount), icon: const Icon(LucideIcons.hash, size: 16), label: const Text('Enter amount')),
                            TextButton.icon(onPressed: widget.onCustomLine, icon: const Icon(LucideIcons.plus, size: 16), label: const Text('Add a custom line')),
                          ]),
                        )
                      : _ItemPicker(
                          catalog: c,
                          currency: widget.currency,
                          category: _category,
                          onCategory: (i) => setState(() => _category = i),
                          search: _search,
                          searchController: _searchCtrl,
                          onSearch: (v) => setState(() => _search = v),
                          lines: widget.lines,
                          onAdd: widget.onAdd,
                          onQty: widget.onQty,
                          onCustomLine: widget.onCustomLine,
                        ),
                ),
        ),
        _BillFooter(
          currency: widget.currency,
          summary: widget.summary,
          preview: widget.preview,
          loading: widget.previewLoading,
          label: widget.customer == null ? 'Next: customer' : 'Review sale',
          onNext: widget.onNext,
        ),
      ],
    );
  }
}

/// Items / Enter amount: a pill track with a sliding white thumb.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});
  final _BillMode mode;
  final ValueChanged<_BillMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = mode == _BillMode.items;
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.slate200.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(Radii.pill)),
      child: Stack(children: [
        AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: items ? Alignment.centerLeft : Alignment.centerRight,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            child: Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.pill), boxShadow: Shadows.card),
            ),
          ),
        ),
        Row(children: [
          Expanded(child: _ModeTab(icon: LucideIcons.layoutGrid, label: 'Items', active: items, onTap: () => onChanged(_BillMode.items))),
          Expanded(child: _ModeTab(icon: LucideIcons.hash, label: 'Enter amount', active: !items, onTap: () => onChanged(_BillMode.amount))),
        ]),
      ]),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({required this.icon, required this.label, required this.active, required this.onTap});
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.slate900 : AppColors.slate500;
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        onTap: () {
          if (!active) Haptics.select();
          onTap();
        },
        borderRadius: BorderRadius.circular(Radii.pill),
        child: Center(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 7),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color, letterSpacing: -0.1))),
          ]),
        ),
      ),
    );
  }
}

class _AmountEntry extends StatelessWidget {
  const _AmountEntry({required this.currency, required this.controller, required this.onChanged, required this.onSubmit});
  final String currency;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Space.page),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: Space.lg),
        Text('Bill amount', style: t.labelLarge?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.xs),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(currency, style: t.headlineMedium?.copyWith(color: AppColors.slate400))),
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?$'))],
              style: t.displayMedium?.copyWith(fontSize: 48),
              decoration: const InputDecoration(hintText: '0', filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero),
              onChanged: onChanged,
              onSubmitted: (_) => onSubmit?.call(),
            ),
          ),
        ]),
        const Divider(),
        const SizedBox(height: Space.sm),
        Text('Type the final bill total as it appears on the receipt. Tax, if any, should already be included.', style: t.bodySmall?.copyWith(color: AppColors.slate400)),
      ]),
    );
  }
}

/// Search + category tabs + item tiles on top, the running bill below.
/// Lazy slivers, so a catalogue of hundreds of items stays smooth.
class _ItemPicker extends StatelessWidget {
  const _ItemPicker({
    required this.catalog,
    required this.currency,
    required this.category,
    required this.onCategory,
    required this.search,
    required this.searchController,
    required this.onSearch,
    required this.lines,
    required this.onAdd,
    required this.onQty,
    required this.onCustomLine,
    this.showBill = true,
    this.searchFocus,
    this.tileWidth = 180,
    this.tileHeight = 124,
    this.sidePadding = Space.page,
    this.sections = false,
  });

  /// Desktop desk: an "All" chip (category -1) that lists every category at once, each under
  /// its own heading, so the whole menu is on screen without tapping through the chips.
  final bool sections;

  /// The running bill under the grid. Off on the desktop desk, where the bill has its own panel.
  final bool showBill;
  final FocusNode? searchFocus;
  final double tileWidth;
  final double tileHeight;
  final double sidePadding;
  final Catalog catalog;
  final String currency;
  final int category;
  final ValueChanged<int> onCategory;
  final String search;
  final TextEditingController searchController;
  final ValueChanged<String> onSearch;
  final List<BillLine> lines;
  final ValueChanged<CatalogItem> onAdd;
  final void Function(int index, int qty) onQty;
  final VoidCallback onCustomLine;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cats = catalog.categories.where((c) => c.items.isNotEmpty).toList();
    final searching = search.trim().length >= 2;
    final q = search.trim().toLowerCase();
    final items = searching
        ? [for (final c in cats) ...c.items.where((i) => i.name.toLowerCase().contains(q))]
        : (cats.isEmpty ? const <CatalogItem>[] : cats[category.clamp(0, cats.length - 1)].items);
    final qtyFor = {for (final l in lines) if (l.itemId != null) l.itemId!: l.qty};
    // Every category on screen at once (desktop desk, "All" chip).
    final all = sections && category < 0;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(sidePadding, 0, sidePadding, Space.md),
            child: Container(
              height: 48,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.hairline), boxShadow: Shadows.card),
              child: TextField(
                controller: searchController,
                focusNode: searchFocus,
                onChanged: onSearch,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'Search ${catalog.itemCount} items',
                  hintStyle: const TextStyle(color: AppColors.slate400, fontWeight: FontWeight.w500),
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  prefixIcon: const Padding(padding: EdgeInsets.only(left: 6), child: Icon(LucideIcons.search, size: 18, color: AppColors.slate500)),
                  prefixIconConstraints: const BoxConstraints(minWidth: 44),
                  suffixIcon: search.isEmpty ? null : IconButton(icon: const Icon(LucideIcons.x, size: 16, color: AppColors.slate500), onPressed: () { searchController.clear(); onSearch(''); }),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                ),
              ),
            ),
          ),
        ),
        if (!searching)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: sidePadding),
                itemCount: cats.length + 1 + (sections ? 1 : 0),
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, n) {
                  if (sections && n == 0) {
                    return _CategoryChip(label: 'All', count: catalog.itemCount, active: all, onTap: () => onCategory(-1));
                  }
                  final i = sections ? n - 1 : n;
                  if (i == cats.length) {
                    return _CategoryChip(label: 'Custom', icon: LucideIcons.plus, active: false, onTap: onCustomLine);
                  }
                  final active = !all && i == category.clamp(0, cats.length - 1);
                  return _CategoryChip(label: cats[i].name, count: cats[i].items.length, active: active, onTap: () => onCategory(i));
                },
              ),
            ),
          ),
        if (searching && items.isEmpty)
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(Space.xl), child: Text('No item matches "$search".', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: AppColors.slate500)))),
        if (all && !searching)
          for (final c in cats) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(sidePadding, Space.xl, sidePadding, Space.md),
                child: Row(children: [
                  Text(c.name, style: t.titleMedium?.copyWith(fontSize: 16)),
                  const SizedBox(width: 8),
                  Text('${c.items.length}', style: t.bodySmall?.copyWith(color: AppColors.slate400, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 12),
                  const Expanded(child: Divider(height: 1, color: AppColors.hairline)),
                ]),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: sidePadding),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: tileWidth, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: tileHeight),
                delegate: SliverChildBuilderDelegate(
                  (_, i) => _ItemTile(item: c.items[i], currency: currency, qty: qtyFor[c.items[i].id] ?? 0, onTap: () => onAdd(c.items[i]), index: i),
                  childCount: c.items.length,
                ),
              ),
            ),
          ]
        else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(sidePadding, Space.lg, sidePadding, Space.sm),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: tileWidth, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: tileHeight),
            delegate: SliverChildBuilderDelegate(
              (_, i) => _ItemTile(item: items[i], currency: currency, qty: qtyFor[items[i].id] ?? 0, onTap: () => onAdd(items[i]), index: i),
              childCount: items.length,
            ),
          ),
        ),
        if (sections) const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
        if (showBill && lines.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, Space.sm),
              child: Row(children: [
                Text('Bill', style: t.titleMedium),
                const SizedBox(width: 8),
                Pill(Fmt.plural(lines.fold(0, (n, l) => n + l.qty), 'item'), small: true, color: AppColors.infoSoft, textColor: AppColors.blueDeep),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
            sliver: SliverToBoxAdapter(
              child: SurfaceCard(
                padding: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < lines.length; i++) ...[
                    if (i > 0) const Divider(height: 1, thickness: 1, color: AppColors.hairline, indent: Space.lg, endIndent: Space.lg),
                    _LineRow(line: lines[i], currency: currency, onQty: (q) => onQty(i, q)),
                  ],
                ]),
              ),
            ),
          ),
        ] else if (showBill)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.xl),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: AppColors.hairline)),
                child: Row(children: [
                  const Icon(LucideIcons.mousePointerClick, size: 18, color: AppColors.slate400),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text('Tap an item to add it. Tap again to add one more.', style: t.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600))),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.active, required this.onTap, this.count, this.icon});
  final String label;
  final int? count;
  final IconData? icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? AppColors.slate900 : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: active ? AppColors.slate900 : AppColors.hairline)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 12, 0),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: AppColors.slate600), const SizedBox(width: 6)],
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: active ? Colors.white : AppColors.slate700)),
              if (count != null) ...[
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: active ? Colors.white.withValues(alpha: 0.18) : AppColors.slate100, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: Text('$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: active ? Colors.white : AppColors.slate500)),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.currency, required this.qty, required this.onTap, required this.index});
  final CatalogItem item;
  final String currency;
  final int qty;
  final VoidCallback onTap;
  final int index;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final selected = qty > 0;
    return FadeSlideIn(
      index: index.clamp(0, 8),
      child: PressScale(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? AppColors.infoSoft : Colors.white,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: selected ? AppColors.blue : AppColors.hairline, width: selected ? 1.5 : 1),
            boxShadow: selected ? Shadows.raised : Shadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                item.image != null
                    ? NetImage(url: item.image, width: 40, height: 40, radius: 12)
                    : IconBox(item.type == 'service' ? LucideIcons.sparkles : LucideIcons.shoppingBag, size: 40, radius: 12, color: item.type == 'service' ? AppColors.purple : AppColors.blueDeep),
                const Spacer(),
                if (selected)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.pill)),
                    child: Text('×$qty', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                  )
                else
                  Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(color: AppColors.slate100, shape: BoxShape.circle),
                    child: const Icon(LucideIcons.plus, size: 14, color: AppColors.slate500),
                  ),
              ]),
              const Spacer(),
              Text(item.name, style: t.titleSmall?.copyWith(fontSize: 13.5, height: 1.15, letterSpacing: -0.1), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(item.price > 0 ? Fmt.money(item.price, currency: currency) : 'Price at counter', style: t.bodySmall?.copyWith(color: item.price > 0 ? AppColors.slate900 : AppColors.warning, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.currency, required this.onQty});
  final BillLine line;
  final String currency;
  final ValueChanged<int> onQty;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.md),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(line.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('${Fmt.money(line.price, currency: currency)} each', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ])),
        _QtyStepper(qty: line.qty, onChanged: onQty),
        const SizedBox(width: Space.md),
        SizedBox(width: 74, child: Text(Fmt.money(line.total, currency: currency), textAlign: TextAlign.right, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
      ]),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({required this.qty, required this.onChanged});
  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, VoidCallback onTap) => InkWell(
          onTap: () {
            Haptics.select();
            onTap();
          },
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(width: 32, height: 32, child: Icon(icon, size: 16, color: AppColors.slate800)),
        );
    return Container(
      decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn(qty == 1 ? LucideIcons.trash2 : LucideIcons.minus, () => onChanged(qty - 1)),
        SizedBox(width: 28, child: Text('$qty', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14))),
        btn(LucideIcons.plus, () => onChanged(qty + 1)),
      ]),
    );
  }
}

/// Sticky footer: subtotal / tax lines / total + reward preview + next button.
class _BillFooter extends StatelessWidget {
  const _BillFooter({required this.currency, required this.summary, required this.preview, required this.loading, required this.label, required this.onNext});
  final String currency;
  final _BillSummary summary;
  final RewardPreview? preview;
  final bool loading;
  final String label;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = summary;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        boxShadow: [BoxShadow(color: AppColors.slate900.withValues(alpha: 0.08), blurRadius: 32, offset: const Offset(0, -10))],
      ),
      padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, Space.lg),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (s.extras.isNotEmpty) _kv(Fmt.plural(s.extras.length, 'extra'), '+ ${Fmt.money(s.extrasTotal, currency: currency)}', t),
          if (s.hasTax) ...[
            _kv('Subtotal', Fmt.money(s.subtotal, currency: currency), t),
            for (final e in s.taxBreakdown) _kv('${e.$1.name} (${e.$1.percentLabel})', Fmt.money(e.$2, currency: currency), t),
            const Divider(height: Space.lg, color: AppColors.hairline),
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('TOTAL', style: t.labelSmall?.copyWith(color: AppColors.slate500, letterSpacing: 1.4, fontSize: 10.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(Fmt.money(s.total, currency: currency), style: t.headlineSmall?.copyWith(fontSize: 30, letterSpacing: -0.8, height: 1.05)),
            ])),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: preview == null
                  ? (loading && s.total >= 1 ? const SizedBox(key: ValueKey('l'), width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const SizedBox.shrink())
                  : Container(
                      key: const ValueKey('p'),
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.success.withValues(alpha: 0.18))),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(LucideIcons.coins, size: 14, color: AppColors.success),
                        const SizedBox(width: 6),
                        Text('Earns ≈ ${Fmt.points(preview!.points)} pts', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ]),
                    ),
            ),
          ]),
          const SizedBox(height: Space.lg),
          GradientButton(label: label, icon: LucideIcons.arrowRight, onPressed: onNext, height: 54),
        ]),
      ),
    );
  }

  Widget _kv(String k, String v, TextTheme t) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [Text(k, style: t.bodySmall?.copyWith(color: AppColors.slate500)), const Spacer(), Text(v, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700))]),
      );
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.preview, required this.currency});
  final RewardPreview preview;
  final String currency;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(Radii.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(LucideIcons.coins, color: AppColors.success, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('Customer earns about ${Fmt.points(preview.points)} points', style: t.titleSmall?.copyWith(color: AppColors.success))),
        ]),
        if (preview.valuePerPoint > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Worth ${Fmt.money(preview.pointsValue, currency: currency)} · final amount decided by the server', style: t.bodySmall?.copyWith(color: AppColors.slate600))),
        for (final r in preview.rules) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${r['name']}: ${r['reward_type'] == 'percentage' ? '${r['reward_value']}%' : '${r['reward_value']} pts'}${(toDouble(r['min_purchase_amount']) ?? 0) > 0 ? ' over ${Fmt.money(toDouble(r['min_purchase_amount']), currency: currency)}' : ''}', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
        if (preview.rules.isEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('No earning rule applies to this amount.', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
      ]),
    );
  }
}

class _CustomerStrip extends StatelessWidget {
  const _CustomerStrip({required this.customer, required this.onChange});
  final PosCustomer customer;
  final VoidCallback onChange;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.md),
      child: Row(children: [
        customer.isGuest
            ? const IconBox(LucideIcons.userRound, size: 44, radius: 14, color: AppColors.slate600, background: AppColors.slate100)
            : Avatar(name: customer.name, size: 44, radius: 14),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(customer.isGuest ? 'Walk-in guest' : customer.name, style: t.titleSmall?.copyWith(fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          // Wraps on a narrow phone or with large text instead of overflowing.
          if (customer.isGuest)
            Text('Bill only: no points, no rewards, no messages.', style: t.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600), maxLines: 2)
          else
          Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(Fmt.maskPhone(customer.phone), style: t.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600)),
            Pill('${Fmt.points(customer.points)} pts', icon: LucideIcons.coins, color: AppColors.successSoft, textColor: AppColors.success, small: true),
            Text(customer.visitsText, style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ])),
        const SizedBox(width: Space.sm),
        OutlinedButton(
          onPressed: onChange,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.slate700,
            side: const BorderSide(color: AppColors.hairline),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            minimumSize: const Size(0, 36),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          child: const Text('Change'),
        ),
      ]),
    );
  }
}

class _CustomerStage extends StatelessWidget {
  const _CustomerStage({required this.onPick, required this.onScan, required this.onGuest});
  final VoidCallback onPick;
  final VoidCallback onScan;
  final VoidCallback onGuest;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(Space.page),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: Space.lg),
        _BigChoice(icon: LucideIcons.scanLine, title: 'Scan customer QR', subtitle: 'From the customer\'s YanoClub app', onTap: onScan),
        const SizedBox(height: Space.md),
        _BigChoice(icon: LucideIcons.smartphone, title: 'Mobile number', subtitle: 'Find or register a customer', onTap: onPick),
        const SizedBox(height: Space.md),
        _BigChoice(key: const ValueKey('customer-guest'), icon: LucideIcons.userRound, title: 'Walk-in guest', subtitle: 'Bill only: no points, no rewards, no messages', onTap: onGuest),
        const Spacer(),
        Text('Points are added to the customer\'s account at this shop only.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate400)),
      ]),
    );
  }
}

class _BigChoice extends StatelessWidget {
  const _BigChoice({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Space.xl),
      child: Row(children: [
        IconBox(icon, size: 52, color: AppColors.blueDeep),
        const SizedBox(width: Space.lg),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: t.titleMedium), Text(subtitle, style: t.bodySmall?.copyWith(color: AppColors.slate500))])),
        const Icon(LucideIcons.chevronRight, color: AppColors.slate400),
      ]),
    );
  }
}

/// Itemised receipt block shared by confirm and result.
class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({required this.summary, required this.currency, this.onDiscount, this.onExtra, this.onQty, this.emptyHint, this.showTotal = true});

  /// Off on the desktop desk, whose panel pins the total under the bill; the card then stops at the lines, tax and discount.
  final bool showTotal;

  /// Desktop desk: the bill is built right here, so each item line gets its quantity stepper.
  final void Function(int index, int qty)? onQty;

  /// Shown instead of the lines while the bill is still empty.
  final String? emptyHint;

  /// Set on the confirm step, where a discount can be added or changed.
  final VoidCallback? onDiscount;

  /// Set on the confirm step: add an extra charge (no index), or change / remove the one tapped.
  final void Function([int? index])? onExtra;
  final _BillSummary summary;
  final String currency;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = summary;
    return SurfaceCard(
      shadow: false,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(children: [
        if (emptyHint != null && !s.hasLines)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(children: [
              const Icon(LucideIcons.mousePointerClick, size: 18, color: AppColors.slate400),
              const SizedBox(width: Space.md),
              Expanded(child: Text(emptyHint!, style: t.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600))),
            ]),
          ),
        if (onQty != null)
          for (var i = 0; i < s.lines.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.lines[i].name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${Fmt.money(s.lines[i].price, currency: currency)} each', style: t.bodySmall?.copyWith(color: AppColors.slate500, fontSize: 11.5)),
                  ]),
                ),
                _QtyStepper(qty: s.lines[i].qty, onChanged: (q) => onQty!(i, q)),
                SizedBox(width: 74, child: Text(Fmt.money(s.lines[i].total, currency: currency), textAlign: TextAlign.right, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800))),
              ]),
            )
        else
        for (final l in s.lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(child: Text(l.qty > 1 ? '${l.qty} × ${l.name}' : l.name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(Fmt.money(l.total, currency: currency), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            ]),
          ),
        // Extra charges: on the confirm step each one can be tapped to change or remove it.
        for (var i = 0; i < s.extras.length; i++)
          InkWell(
            key: ValueKey('extra-line-$i'),
            onTap: onExtra == null ? null : () => onExtra!(i),
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                const Icon(LucideIcons.plus, size: 13, color: AppColors.slate500),
                const SizedBox(width: 5),
                Expanded(child: Text(s.extras[i].name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text(Fmt.money(s.extras[i].total, currency: currency), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                if (onExtra != null) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(LucideIcons.pencil, size: 13, color: AppColors.slate400)),
              ]),
            ),
          ),
        if (s.hasLines) const Divider(height: 16),
        if (s.hasTax) ...[
          Row(children: [Text('Subtotal', style: t.bodySmall?.copyWith(color: AppColors.slate500)), const Spacer(), Text(Fmt.money(s.subtotal, currency: currency), style: t.bodySmall)]),
          for (final e in s.taxBreakdown) ...[
            const SizedBox(height: 4),
            Row(children: [Text('${e.$1.name} ${e.$1.percentLabel}', style: t.bodySmall?.copyWith(color: AppColors.slate500)), const Spacer(), Text(Fmt.money(e.$2, currency: currency), style: t.bodySmall)]),
          ],
          const SizedBox(height: 6),
        ],
        if (s.hasDiscount) ...[
          Row(children: [Text('Bill', style: t.bodyMedium?.copyWith(color: AppColors.slate500)), const Spacer(), Text(Fmt.money(s.gross, currency: currency), style: t.bodyMedium)]),
          const SizedBox(height: 4),
          Row(children: [
            Text('Discount', style: t.bodyMedium?.copyWith(color: AppColors.success, fontWeight: FontWeight.w600)),
            const Spacer(),
            Text('− ${Fmt.money(s.discount, currency: currency)}', style: t.bodyMedium?.copyWith(color: AppColors.success, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
        ],
        if (showTotal) Row(children: [Text(s.hasDiscount ? 'To pay' : 'Total', style: t.titleMedium), const Spacer(), Text(Fmt.money(s.total, currency: currency), style: t.titleLarge)]),
        if (onExtra != null) ...[
          const Divider(height: 20, color: AppColors.hairline),
          InkWell(
            key: const ValueKey('extra-row'),
            onTap: () => onExtra!(),
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                const Icon(LucideIcons.circlePlus, size: 17, color: AppColors.blueDeep),
                const SizedBox(width: 8),
                Expanded(child: Text(s.extras.isEmpty ? 'Add an extra charge' : 'Add another extra', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.blueDeep))),
                Text('Add', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.blueDeep)),
              ]),
            ),
          ),
        ],
        if (onDiscount != null) ...[
          Divider(height: onExtra != null ? 12 : 20, color: AppColors.hairline),
          InkWell(
            key: const ValueKey('discount-row'),
            onTap: onDiscount,
            borderRadius: BorderRadius.circular(Radii.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon(LucideIcons.badgePercent, size: 17, color: s.hasDiscount ? AppColors.success : AppColors.blueDeep),
                const SizedBox(width: 8),
                Expanded(child: Text(s.hasDiscount ? 'Discount of ${Fmt.money(s.discount, currency: currency)} given' : 'Give a discount', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: s.hasDiscount ? AppColors.slate800 : AppColors.blueDeep))),
                Text(s.hasDiscount ? 'Change' : 'Add', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.blueDeep)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

// ── Stamp card selection on the purchase screen ──────────────────────────────

/// One stamp card the owner can pick for this bill, with the customer's progress when started.
class StampChoice {
  const StampChoice({required this.card, this.progress});
  final Map<String, dynamic> card; // rewards menu entry: id, name, total_stamps, final_reward
  final CustomerStampCard? progress;

  int get id => toInt(card['id']);
  String get name => toStr(card['name']) ?? 'Stamp card';
  int get total => toInt(card['total_stamps']);
  bool get started => progress != null && progress!.status == 'pending' && progress!.filledStamps > 0;

  /// "3 of 8 stamps · next: Free cookie at 4" for a started card, "6 stamps → Free coffee" for a new one.
  String get subtitle {
    final reward = toStr(card['final_reward']);
    if (!started) return '$total stamps${reward == null || reward.isEmpty ? '' : ' → $reward'}';
    final filled = progress!.filledStamps;
    final next = progress!.milestones.map((m) => (toInt(m['count']), toStr(m['reward']) ?? toStr(m['reward_text']) ?? '')).where((m) => m.$1 > filled).toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    final nextText = next.isNotEmpty ? ' · next: ${next.first.$2} at ${next.first.$1}' : (reward == null || reward.isEmpty ? '' : ' → $reward');
    return '$filled of $total stamps$nextText';
  }
}

/// Cards the owner may stamp on this bill: active designs of the shop (rewards menu) that this
/// customer has not completed or claimed. Started cards first, so the one in progress is easy to find.
List<StampChoice> eligibleStampChoices(List<Map<String, dynamic>> designs, List<CustomerStampCard> progress) {
  final byCard = {for (final p in progress) p.stampCardId: p};
  final out = <StampChoice>[];
  for (final d in designs) {
    final p = byCard[toInt(d['id'])];
    final total = toInt(d['total_stamps']);
    if (total < 1) continue;
    if (p != null && (p.isClaimed || p.isComplete || (p.status != 'pending' && p.status != 'not_started'))) continue;
    out.add(StampChoice(card: d, progress: p));
  }
  out.sort((a, b) => (b.started ? 1 : 0).compareTo(a.started ? 1 : 0));
  return out;
}

class StampCardPicker extends ConsumerWidget {
  const StampCardPicker({super.key, required this.customerId, required this.selected, required this.onChanged});
  final int customerId;
  final Map<String, dynamic>? selected;
  final ValueChanged<Map<String, dynamic>?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final menu = ref.watch(merchantRewardsMenuProvider);
    final progress = ref.watch(merchantCustomerStampsProvider(customerId));
    final industry = IndustryTheme.of(ref.watch(sessionProvider).value?.merchant?.category);

    final designs = menu.value?.stampCards ?? const <Map<String, dynamic>>[];

    Widget body;
    if (menu.isLoading || progress.isLoading) {
      body = const SkeletonCard(height: 72);
    } else if (menu.hasError) {
      body = InlineError(error: menu.error!, onRetry: () => ref.invalidate(merchantRewardsMenuProvider));
    } else if (progress.hasError) {
      body = InlineError(error: progress.error!, onRetry: () => ref.invalidate(merchantCustomerStampsProvider(customerId)));
    } else {
      final choices = eligibleStampChoices(designs, progress.value ?? const []);
      body = choices.isEmpty
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.lg),
              decoration: BoxDecoration(color: AppColors.slate50, borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: AppColors.hairline)),
              child: Column(children: [
                const Icon(LucideIcons.stamp, color: AppColors.slate400),
                const SizedBox(height: 6),
                Text('No stamp card to add', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  designs.isEmpty ? 'No active stamp cards yet. Create one in Rewards.' : 'This customer has completed every active card.',
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: AppColors.slate500),
                ),
              ]),
            )
          : Column(children: [
              for (final c in choices)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: _StampChoiceTile(
                    choice: c,
                    industry: industry,
                    selected: selected != null && toInt(selected!['id']) == c.id,
                    // Tap again to clear: a stamp is never required.
                    onTap: () => onChanged(selected != null && toInt(selected!['id']) == c.id ? null : c.card),
                  ),
                ),
            ]);
    }

    return SurfaceCard(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(color: AppColors.blueDeep, shape: BoxShape.circle),
            child: const Icon(LucideIcons.stamp, size: 16, color: Colors.white),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Stamp card', style: t.titleMedium),
              const SizedBox(height: 2),
              Text("Tap a card to add this bill's stamp. Never required.", style: t.bodySmall?.copyWith(color: AppColors.slate500)),
            ]),
          ),
        ]),
        const SizedBox(height: Space.md),
        body,
      ]),
    );
  }
}

class _StampChoiceTile extends StatelessWidget {
  const _StampChoiceTile({required this.choice, required this.industry, required this.selected, required this.onTap});
  final StampChoice choice;
  final IndustryTheme industry;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      selected: selected,
      button: true,
      label: '${choice.name}, ${choice.subtitle}',
      child: Material(
        color: selected ? AppColors.infoSoft : Colors.white,
        borderRadius: BorderRadius.circular(Radii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: () {
            Haptics.select();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: selected ? AppColors.blueDeep : AppColors.hairline, width: selected ? 1.6 : 1),
            ),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: industry.accentSoft, borderRadius: BorderRadius.circular(Radii.sm)),
                child: Icon(industry.stampIcon, color: industry.accent, size: 24),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(choice.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(choice.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  if (choice.started) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.pill),
                      child: LinearProgressIndicator(value: choice.progress!.progress, minHeight: 5, backgroundColor: AppColors.slate100, color: AppColors.blueDeep),
                    ),
                  ],
                ]),
              ),
              const SizedBox(width: Space.sm),
              Icon(selected ? LucideIcons.circleCheck : LucideIcons.circle, color: selected ? AppColors.blueDeep : AppColors.slate300, size: 24),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── Extras: cashback / voucher with this sale ───────────────────────────────

class _ExtrasCard extends ConsumerWidget {
  const _ExtrasCard({required this.stampCard, required this.cashback, required this.voucher, required this.onStampCard, required this.onCashback, required this.onVoucher});
  final Map<String, dynamic>? stampCard;
  final Map<String, dynamic>? cashback;
  final Map<String, dynamic>? voucher;
  final ValueChanged<Map<String, dynamic>?> onStampCard;
  final ValueChanged<Map<String, dynamic>?> onCashback;
  final ValueChanged<Map<String, dynamic>?> onVoucher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menu = ref.watch(merchantRewardsMenuProvider);
    final t = Theme.of(context).textTheme;
    return menu.when(
      loading: () => const SkeletonCard(height: 72),
      error: (_, __) => const SizedBox.shrink(),
      data: (m) {
        // Stamp cards have their own section (StampCardPicker); this card holds cashback and vouchers.
        if (m.cashbacks.isEmpty && m.vouchers.isEmpty) return const SizedBox.shrink();
        return SurfaceCard(
          shadow: false,
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(LucideIcons.gift, size: 18, color: AppColors.purple),
              const SizedBox(width: 8),
              Text('Add with this sale', style: t.titleSmall),
              const Spacer(),
              Text('optional', style: t.bodySmall?.copyWith(color: AppColors.slate400)),
            ]),
            const SizedBox(height: Space.sm),
            if (m.cashbacks.isNotEmpty)
              _ExtraRow(
                icon: LucideIcons.banknote,
                color: AppColors.success,
                title: 'Cashback',
                value: cashback == null ? null : '${Fmt.money(toDouble(cashback!['value']), currency: m.currency)} · ${cashback!['name']}',
                onTap: () async {
                  final pick = await _pick(context, 'Cashback', m.cashbacks, (c) => ('${Fmt.money(toDouble(c['value']), currency: m.currency)} · ${c['name']}', c['validity'] != null ? 'Valid ${c['validity']} days' : 'No expiry'), current: cashback);
                  if (pick != null) onCashback(pick.value);
                },
              ),
            if (m.vouchers.isNotEmpty)
              _ExtraRow(
                icon: LucideIcons.ticket,
                color: AppColors.voucherRed,
                title: 'Voucher / scratch card',
                value: voucher == null ? null : toStr(voucher!['title']),
                onTap: () async {
                  final pick = await _pick(context, 'Voucher or scratch card', m.vouchers, (v) => (toStr(v['title']) ?? 'Voucher', [v['type'] == 'scratch' ? 'Scratch card' : 'Voucher', if (v['reward_type'] == 'percent') '${v['reward_value']}% off', if (v['reward_type'] == 'fixed') '${Fmt.money(toDouble(v['reward_value']), currency: m.currency)} off', if (v['expiry_date'] != null) 'till ${v['expiry_date']}'].join(' · ')), current: voucher);
                  if (pick != null) onVoucher(pick.value);
                },
              ),
          ]),
        );
      },
    );
  }

  /// Picker sheet. Returns `_Pick(null)` for "None", null when dismissed.
  Future<_Pick?> _pick(BuildContext context, String title, List<Map<String, dynamic>> options, (String, String) Function(Map<String, dynamic>) label, {Map<String, dynamic>? current}) {
    return showAppSheet<_Pick>(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.sm), child: Text(title, style: Theme.of(context).textTheme.headlineSmall)),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const IconBox(LucideIcons.ban, size: 36, color: AppColors.slate500),
          title: const Text('None'),
          trailing: current == null ? const Icon(LucideIcons.check, color: AppColors.blueDeep, size: 18) : null,
          onTap: () => Navigator.pop(context, const _Pick(null)),
        ),
        for (final o in options)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconBox(LucideIcons.gift, size: 36, color: AppColors.purple),
            title: Text(label(o).$1, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(label(o).$2, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: current != null && current['id'] == o['id'] ? const Icon(LucideIcons.check, color: AppColors.blueDeep, size: 18) : null,
            onTap: () => Navigator.pop(context, _Pick(o)),
          ),
      ]),
    );
  }
}

class _Pick {
  const _Pick(this.value);
  final Map<String, dynamic>? value;
}

class _ExtraRow extends StatelessWidget {
  const _ExtraRow({required this.icon, required this.color, required this.title, required this.value, required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String? value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final on = value != null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: IconBox(icon, size: 36, color: on ? color : AppColors.slate400),
      title: Text(title, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
      subtitle: Text(value ?? 'None', style: t.bodySmall?.copyWith(color: on ? color : AppColors.slate400, fontWeight: on ? FontWeight.w700 : FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Pill(on ? 'Change' : 'Add', color: on ? AppColors.slate100 : AppColors.infoSoft, textColor: on ? AppColors.slate700 : AppColors.blueDeep, small: true),
      onTap: () {
        Haptics.select();
        onTap();
      },
    );
  }
}

class _ConfirmStage extends ConsumerWidget {
  const _ConfirmStage({
    required this.currency,
    required this.summary,
    required this.customer,
    required this.preview,
    required this.error,
    required this.submitting,
    required this.onSubmit,
    required this.onChangeCustomer,
    required this.staffId,
    required this.onStaff,
    required this.stampCard,
    required this.cashback,
    required this.voucher,
    required this.onStampCard,
    required this.onCashback,
    required this.onVoucher,
    required this.saleFieldValues,
    required this.showSaleFieldErrors,
    required this.onSaleField,
    required this.paymentOptions,
    required this.payment,
    required this.onPayment,
    this.onDiscount,
    this.onExtra,
    this.onScanCustomer,
    this.onGuest,
    this.onQty,
    this.blockedLabel,
    this.blockedAction,
    this.desk = false,
  });

  /// Desktop desk: the bill comes straight after the customer (it is being built here), and
  /// the amount to pay stays in view above the button while the panel scrolls.
  final bool desk;

  /// Desktop desk only: bill a walk-in guest while no customer is chosen.
  final VoidCallback? onGuest;

  /// Desktop desk only: scan the customer's QR while none is chosen yet.
  final VoidCallback? onScanCustomer;

  /// Desktop desk only: change an item's quantity on the bill itself.
  final void Function(int index, int qty)? onQty;

  /// Desktop desk only: why the sale cannot be confirmed yet ("Add the customer"). Shown on the
  /// button, which then runs [blockedAction] (or is disabled without one).
  final String? blockedLabel;
  final VoidCallback? blockedAction;

  /// Opens the discount sheet; null when the server cannot store a discount.
  final VoidCallback? onDiscount;

  /// Adds an extra charge to the bill, or opens the one at the given index.
  final void Function([int? index])? onExtra;
  final List<PaymentOption> paymentOptions;
  final String? payment;
  final ValueChanged<String> onPayment;
  final Map<String, String> saleFieldValues;
  final bool showSaleFieldErrors;
  final void Function(String key, String value) onSaleField;
  final String currency;
  final _BillSummary summary;

  /// Always set on the phone (the step comes after choosing the customer). On the desktop
  /// desk the bill can be built first, so it may still be null.
  final PosCustomer? customer;
  final RewardPreview? preview;
  final ApiException? error;
  final bool submitting;
  final VoidCallback onSubmit;
  final VoidCallback onChangeCustomer;
  final int? staffId;
  final ValueChanged<int?> onStaff;
  final Map<String, dynamic>? stampCard;
  final Map<String, dynamic>? cashback;
  final Map<String, dynamic>? voucher;
  final ValueChanged<Map<String, dynamic>?> onStampCard;
  final ValueChanged<Map<String, dynamic>?> onCashback;
  final ValueChanged<Map<String, dynamic>?> onVoucher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final staff = ref.watch(merchantStaffProvider).value ?? const [];
    final saleFields = ref.watch(merchantCatalogProvider).value?.saleFields ?? const <SaleField>[];
    final extrasCount = [stampCard, cashback, voucher].where((e) => e != null).length;
    final customer = this.customer;
    final memory = customer == null || customer.isGuest ? null : ref.watch(merchantCustomerSaleFieldsProvider(customer.id)).value;
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(Space.page),
          children: [
            customer != null ? _CustomerStrip(customer: customer, onChange: onChangeCustomer) : _AddCustomerCard(onFind: onChangeCustomer, onScan: onScanCustomer, onGuest: onGuest),
            if (desk) ...[
              const SizedBox(height: Space.md),
              _ReceiptCard(summary: summary, currency: currency, onDiscount: onDiscount, onExtra: onExtra, onQty: onQty, emptyHint: 'Pick items on the left. The bill builds up here.', showTotal: false),
            ],
            if (saleFields.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              SaleFieldsForm(fields: saleFields, values: saleFieldValues, onChanged: onSaleField, showErrors: showSaleFieldErrors, suggestions: memory?.values ?? const {}, sets: memory?.sets ?? const [], columns: desk ? 2 : 1),
            ],
            if (!desk) ...[
              const SizedBox(height: Space.lg),
              _ReceiptCard(summary: summary, currency: currency, onDiscount: onDiscount, onExtra: onExtra),
            ],
            // How the customer is paying: Cash unless the cashier picks another. Chosen here,
            // on the review step, so the bill screen stays about the items.
            if (paymentOptions.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              SurfaceCard(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PaymentMethodPicker(options: paymentOptions, selected: payment, onChanged: onPayment),
                  if (paymentOptions.where((o) => o.key == payment).firstOrNull?.pending ?? false)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Text('${customer?.name ?? 'The customer'} pays later. The sale is recorded now and stays under Pending in Sales until you mark it paid.', style: t.bodySmall?.copyWith(color: AppColors.warning, fontWeight: FontWeight.w600)),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: Space.md),
            // On the desk the pinned total already says "Earns ≈ N pts"; the card would say it twice.
            if (preview != null && !desk) ...[_PreviewCard(preview: preview!, currency: currency), const SizedBox(height: Space.md)],
            // Stamps, cashback and vouchers go to a customer: offered once one is chosen (never to a guest).
            if (customer != null && !customer.isGuest) ...[
              StampCardPicker(customerId: customer.id, selected: stampCard, onChanged: onStampCard),
              const SizedBox(height: Space.md),
              _ExtrasCard(stampCard: stampCard, cashback: cashback, voucher: voucher, onStampCard: onStampCard, onCashback: onCashback, onVoucher: onVoucher),
            ],
            if (staff.isNotEmpty) ...[
              const SizedBox(height: Space.lg),
              DropdownButtonFormField<int?>(
                value: staffId,
                decoration: const InputDecoration(labelText: 'Served by (optional)', prefixIcon: Icon(LucideIcons.userRound, size: 20)),
                items: [const DropdownMenuItem<int?>(value: null, child: Text('—')), for (final s in staff) DropdownMenuItem<int?>(value: toInt(s['id']), child: Text(toStr(s['name']) ?? ''))],
                onChanged: onStaff,
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: Space.lg),
              Container(
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(color: error!.isNetwork ? AppColors.warningSoft : AppColors.dangerSoft, borderRadius: BorderRadius.circular(Radii.md)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(error!.isNetwork ? LucideIcons.wifiOff : LucideIcons.circleAlert, color: error!.isNetwork ? AppColors.warning : AppColors.danger, size: 20),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(
                    error!.isNetwork
                        ? 'We could not confirm whether this sale was saved. Tap Retry — it is safe, the same sale will never be recorded twice.'
                        : error!.message,
                    style: t.bodySmall?.copyWith(color: AppColors.slate800, fontWeight: FontWeight.w600),
                  )),
                ]),
              ),
            ],
          ],
        ),
      ),
      if (desk)
        Container(
          key: const ValueKey('desk-total'),
          padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.md),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.hairline))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(summary.hasDiscount ? 'TO PAY' : 'TOTAL', style: t.labelSmall?.copyWith(color: AppColors.slate500, letterSpacing: 1.4, fontSize: 10.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(Fmt.money(summary.total, currency: currency), style: t.headlineSmall?.copyWith(fontSize: 28, letterSpacing: -0.6, height: 1.05)),
              ]),
            ),
            if (preview != null && summary.total >= 1)
              Container(
                margin: const EdgeInsets.only(bottom: 3),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.success.withValues(alpha: 0.18))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.coins, size: 14, color: AppColors.success),
                  const SizedBox(width: 6),
                  Text('Earns ≈ ${Fmt.points(preview!.points)} pts', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ]),
              ),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.page),
        child: blockedLabel != null
            ? GradientButton(key: const ValueKey('desk-blocked'), label: blockedLabel!, icon: blockedAction == null ? null : LucideIcons.userPlus, onPressed: blockedAction)
            : GradientButton(
                label: error != null ? 'Retry' : ((customer?.isGuest ?? false) ? 'Record guest bill' : (extrasCount > 0 ? 'Confirm sale + ${Fmt.plural(extrasCount, 'reward')}' : 'Confirm & add points')),
                icon: LucideIcons.check,
                loading: submitting,
                onPressed: onSubmit,
                gradient: AppColors.greenGradient,
              ),
      ),
    ]);
  }
}

class _DoneStage extends StatelessWidget {
  const _DoneStage({
    required this.currency,
    required this.summary,
    required this.customer,
    required this.result,
    required this.extras,
    required this.extrasPending,
    required this.extrasExpected,
    required this.onRetryExtra,
    required this.onAnother,
    this.payment,
    this.onOpenCustomer,
  });

  /// Desktop desk: open the customer on top of the desk. The phone replaces the sale screen with it.
  final VoidCallback? onOpenCustomer;

  /// How this sale was paid (null on servers without payment tracking).
  final PaymentOption? payment;
  final String currency;
  final _BillSummary summary;
  final PosCustomer customer;
  final SaleResult result;
  final List<_ExtraResult> extras;
  final bool extrasPending;
  final List<String> extrasExpected;
  final ValueChanged<String> onRetryExtra;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xxl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: Space.lg),
            Container(width: 92, height: 92, decoration: const BoxDecoration(gradient: AppColors.greenGradient, shape: BoxShape.circle), child: const Icon(LucideIcons.check, color: Colors.white, size: 46)),
            const SizedBox(height: Space.xl),
            Text(result.duplicate ? 'Already recorded' : (customer.isGuest ? 'Guest bill recorded' : 'Sale recorded'), style: t.headlineMedium),
            const SizedBox(height: Space.sm),
            Text(
              result.duplicate
                  ? (customer.isGuest ? 'This bill was saved earlier.' : 'This sale was saved earlier. No duplicate points were added.')
                  : (customer.isGuest ? 'Counted in today\'s takings. No customer, so no points or messages.' : 'Confirmed by YanoClub.'),
              style: t.bodyMedium?.copyWith(color: AppColors.slate500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Space.xxl),
            SurfaceCard(
              child: Column(children: [
                _kv('Customer', customer.isGuest ? 'Walk-in guest' : customer.name, t),
                if (summary.hasDiscount && !result.duplicate) ...[
                  _kv('Bill', Fmt.money(summary.gross, currency: currency), t),
                  _kv('Discount', '− ${Fmt.money(summary.discount, currency: currency)}', t),
                  _kv('Paid', Fmt.money(result.amount ?? summary.total, currency: currency), t),
                ] else
                  _kv('Bill', Fmt.money(result.amount ?? summary.total, currency: currency), t),
                // A retried sale keeps the method it was first saved with, so nothing is claimed for a duplicate.
                if (payment != null && !result.duplicate) _kv('Payment', payment!.pending ? 'Pending' : payment!.label, t),
                if (!customer.isGuest) _kv('Points added', '+${Fmt.points(result.pointsEarned)}', t, highlight: true),
                _kv('Reference', '#${result.purchaseId}', t),
              ]),
            ),
            if (extrasExpected.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              SurfaceCard(
                shadow: false,
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Rewards with this sale', style: t.titleSmall),
                  const SizedBox(height: 4),
                  for (final kind in extrasExpected)
                    // Several cards can be stamped by one sale: one row per result, a spinner while none yet.
                    for (final r in _rowsFor(extras, kind))
                    Builder(builder: (_) {
                      final label = switch (kind) { 'stamp' => 'Stamp', 'cashback' => 'Cashback', _ => 'Voucher' };
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: r == null
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Icon(r.ok ? LucideIcons.circleCheck : LucideIcons.circleAlert, color: r.ok ? AppColors.success : AppColors.danger, size: 22),
                        title: Text(r?.label ?? label, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        subtitle: Text(r?.message ?? 'Adding…', style: t.bodySmall?.copyWith(color: r == null ? AppColors.slate400 : (r.ok ? AppColors.success : AppColors.danger))),
                        trailing: r != null && !r.ok && !extrasPending ? TextButton(onPressed: () => onRetryExtra(kind), child: const Text('Retry')) : null,
                      );
                    }),
                ]),
              ),
            ],
            if (summary.hasLines) ...[const SizedBox(height: Space.md), _ReceiptCard(summary: summary, currency: currency)],
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.page),
        child: Column(children: [
          GradientButton(label: 'New sale', icon: LucideIcons.plus, onPressed: onAnother),
          if (!customer.isGuest) ...[
            const SizedBox(height: Space.sm),
            OutlinedButton(onPressed: onOpenCustomer ?? () => context.pushReplacement('/merchant/customers/${customer.id}'), child: const Text('Open customer · redeem rewards')),
          ],
        ]),
      ),
    ]);
  }

  Widget _kv(String k, String v, TextTheme t, {bool highlight = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [Text(k, style: t.bodyMedium?.copyWith(color: AppColors.slate500)), const Spacer(), Text(v, style: t.titleSmall?.copyWith(color: highlight ? AppColors.success : null))]),
      );
}

/// Results of one reward kind, or a single null (still running) while there are none yet.
List<_ExtraResult?> _rowsFor(List<_ExtraResult> extras, String kind) {
  final rows = extras.where((e) => e.kind == kind).toList();
  return rows.isEmpty ? const [null] : rows;
}

/// Discount for this bill: type what you take off, or what the customer pays instead.
/// Pops with the discount (0 removes it).
class _DiscountSheet extends StatefulWidget {
  const _DiscountSheet({required this.currency, required this.gross, required this.current});
  final String currency;
  final double gross;
  final double current;
  @override
  State<_DiscountSheet> createState() => _DiscountSheetState();
}

class _DiscountSheetState extends State<_DiscountSheet> {
  static String _plain(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  late final _off = TextEditingController(text: widget.current > 0 ? _plain(widget.current) : '');
  late final _pays = TextEditingController(text: widget.current > 0 ? _plain(widget.gross - widget.current) : '');

  /// The most that can come off: the customer still pays at least 1.
  double get _max => double.parse((widget.gross - 1).toStringAsFixed(2));
  double get _value => double.tryParse(_off.text) ?? 0;
  bool get _tooMuch => _value > _max;

  void _fromOff(String v) {
    final d = double.tryParse(v);
    _pays.text = d == null || d <= 0 || d > _max ? '' : _plain(double.parse((widget.gross - d).toStringAsFixed(2)));
    setState(() {});
  }

  void _fromPays(String v) {
    final p = double.tryParse(v);
    _off.text = p == null || p < 1 || p >= widget.gross ? '' : _plain(double.parse((widget.gross - p).toStringAsFixed(2)));
    setState(() {});
  }

  @override
  void dispose() {
    _off.dispose();
    _pays.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final money = [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?$'))];
    final ok = _value > 0 && !_tooMuch;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: 2), child: Text('Discount', style: t.headlineSmall)),
      Text('Bill ${Fmt.money(widget.gross, currency: widget.currency)}. Points are added on what the customer pays.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.lg),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            key: const ValueKey('discount-amount'),
            controller: _off,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: money,
            decoration: InputDecoration(labelText: 'Discount', prefixText: '${widget.currency} ', errorText: _tooMuch ? 'Max ${_plain(_max)}' : null),
            onChanged: _fromOff,
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: TextField(
            key: const ValueKey('discount-pays'),
            controller: _pays,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: money,
            decoration: InputDecoration(labelText: 'Customer pays', prefixText: '${widget.currency} '),
            onChanged: _fromPays,
          ),
        ),
      ]),
      const SizedBox(height: Space.xl),
      GradientButton(
        label: ok ? 'Give ${Fmt.money(_value, currency: widget.currency)} discount' : 'Give discount',
        onPressed: ok ? () => closeAppSheet(context, double.parse(_value.toStringAsFixed(2))) : null,
      ),
      if (widget.current > 0)
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: TextButton(key: const ValueKey('discount-remove'), onPressed: () => closeAppSheet(context, 0.0), child: const Text('Remove discount')),
        ),
    ]);
  }
}

/// What the extra-charge sheet hands back: the line to keep, or a request to remove it.
class _ExtraEdit {
  const _ExtraEdit.save(BillLine this.line) : remove = false;
  const _ExtraEdit.remove()
      : line = null,
        remove = true;
  final BillLine? line;
  final bool remove;
}

/// An extra charge on this bill: what it is for and how much.
class _ExtraSheet extends StatefulWidget {
  const _ExtraSheet({required this.currency, this.current});
  final String currency;

  /// The extra being changed; null when adding one.
  final BillLine? current;
  @override
  State<_ExtraSheet> createState() => _ExtraSheetState();
}

class _ExtraSheetState extends State<_ExtraSheet> {
  static String _plain(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  late final _title = TextEditingController(text: widget.current?.name ?? '');
  late final _charge = TextEditingController(text: widget.current == null ? '' : _plain(widget.current!.price));
  final _chargeFocus = FocusNode();

  double get _amount => double.tryParse(_charge.text) ?? 0;
  bool get _ok => _title.text.trim().isNotEmpty && _amount > 0;

  void _save() {
    if (_ok) closeAppSheet(context, _ExtraEdit.save(BillLine(name: _title.text.trim(), price: double.parse(_amount.toStringAsFixed(2)), qty: 1)));
  }

  @override
  void dispose() {
    _title.dispose();
    _charge.dispose();
    _chargeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final editing = widget.current != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: 2), child: Text(editing ? 'Extra charge' : 'Add an extra charge', style: t.headlineSmall)),
      Text('Anything on top of the bill: it is added to the total and shown as its own line.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.lg),
      TextField(
        key: const ValueKey('extra-title'),
        controller: _title,
        autofocus: !editing,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Title', hintText: 'Engine wash, polish, pickup', floatingLabelBehavior: FloatingLabelBehavior.always, counterText: ''),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _chargeFocus.requestFocus(),
      ),
      const SizedBox(height: Space.md),
      TextField(
        key: const ValueKey('extra-charge'),
        controller: _charge,
        focusNode: _chargeFocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?$'))],
        decoration: InputDecoration(labelText: 'Charge', prefixText: '${widget.currency} ', floatingLabelBehavior: FloatingLabelBehavior.always),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _save(),
      ),
      const SizedBox(height: Space.xl),
      GradientButton(label: editing ? 'Save' : (_ok ? 'Add ${Fmt.money(_amount, currency: widget.currency)} to the bill' : 'Add to the bill'), onPressed: _ok ? _save : null),
      if (editing)
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: TextButton(
            key: const ValueKey('extra-remove'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => closeAppSheet(context, const _ExtraEdit.remove()),
            child: const Text('Remove this extra'),
          ),
        ),
    ]);
  }
}
