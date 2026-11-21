part of 'sale_screen.dart';

// ── Desktop billing desk ─────────────────────────────────────────────────────
//
// The same sale as the phone's New sale (one state, one submit path), laid out for
// a wide window: the catalogue on the left, the live bill on the right. Nothing is
// decided here; these widgets only arrange what _NewSaleScreenState already holds.

/// Left side of the desk: Items / Enter amount, then the catalogue grid or the amount field.
class _DeskItems extends StatefulWidget {
  const _DeskItems({
    super.key,
    required this.currency,
    required this.mode,
    required this.onMode,
    required this.catalog,
    required this.lines,
    required this.onAdd,
    required this.onQty,
    required this.onCustomLine,
    required this.onClear,
    required this.amountText,
    required this.onAmountChanged,
    required this.onRetryCatalog,
    required this.searchFocus,
    this.locked = false,
  });

  final String currency;
  final _BillMode mode;
  final ValueChanged<_BillMode> onMode;
  final AsyncValue<Catalog> catalog;
  final List<BillLine> lines;
  final ValueChanged<CatalogItem> onAdd;
  final void Function(int index, int qty) onQty;
  final VoidCallback onCustomLine;

  /// Empties the bill's items; null when there is nothing to clear.
  final VoidCallback? onClear;
  final String amountText;
  final ValueChanged<String> onAmountChanged;
  final VoidCallback onRetryCatalog;
  final FocusNode searchFocus;

  /// A sale was just recorded: the catalogue waits until "New sale" is pressed.
  final bool locked;

  @override
  State<_DeskItems> createState() => _DeskItemsState();
}

class _DeskItemsState extends State<_DeskItems> {
  int _category = -1; // "All": the whole menu on screen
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
    final itemsMode = widget.mode == _BillMode.items;
    final catalogEmpty = widget.catalog.value?.isEmpty ?? false;

    final body = !itemsMode
        ? Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _AmountEntry(currency: widget.currency, controller: _amountCtrl, onChanged: widget.onAmountChanged, onSubmit: null),
            ),
          )
        : widget.catalog.when(
            loading: () => const SkeletonList(count: 4, height: 64, padding: EdgeInsets.zero),
            error: (e, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Could not load your items.', style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
              TextButton(onPressed: widget.onRetryCatalog, child: const Text('Retry')),
              OutlinedButton(onPressed: () => widget.onMode(_BillMode.amount), child: const Text('Enter the amount instead')),
            ]),
            data: (c) => catalogEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const IconBox(LucideIcons.packageOpen, size: 64, color: AppColors.blueDeep),
                      const SizedBox(height: Space.md),
                      Text('No products or services yet', style: t.titleMedium),
                      const SizedBox(height: 4),
                      Text('Add them under Shop, or just type the bill amount.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                      const SizedBox(height: Space.lg),
                      OutlinedButton.icon(onPressed: () => widget.onMode(_BillMode.amount), icon: const Icon(LucideIcons.hash, size: 16), label: const Text('Enter amount')),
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
                    showBill: false,
                    searchFocus: widget.searchFocus,
                    tileWidth: 184,
                    tileHeight: 120,
                    sidePadding: 0,
                    sections: true,
                  ),
          );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        SizedBox(width: 320, child: _ModeSwitch(mode: widget.mode, onChanged: widget.onMode)),
        const Spacer(),
        if (itemsMode && widget.onClear != null)
          TextButton.icon(
            key: const ValueKey('desk-clear'),
            onPressed: widget.onClear,
            style: TextButton.styleFrom(foregroundColor: AppColors.slate600, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 14)),
            icon: const Icon(LucideIcons.eraser, size: 16),
            label: const Text('Clear items'),
          ),
      ]),
      const SizedBox(height: Space.lg),
      Expanded(
        // After a sale the catalogue is dimmed: the next tap should be "New sale", not a stray item.
        child: IgnorePointer(
          ignoring: widget.locked,
          child: AnimatedOpacity(duration: const Duration(milliseconds: 200), opacity: widget.locked ? 0.45 : 1, child: body),
        ),
      ),
      const SizedBox(height: Space.sm),
      const _ShortcutHints(),
    ]);
  }
}

/// The keys that drive the desk without the mouse.
class _ShortcutHints extends StatelessWidget {
  const _ShortcutHints();

  @override
  Widget build(BuildContext context) {
    Widget key(String k, String what) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.hairline)),
            child: Text(k, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.slate700)),
          ),
          const SizedBox(width: 6),
          Text(what, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate500)),
        ]);
    return Wrap(spacing: 18, runSpacing: 6, children: [
      key('F2', 'Customer'),
      key('F3', 'Search items'),
      key('F4', 'Hold bill'),
      key('Ctrl + Enter', 'Confirm sale'),
    ]);
  }
}

/// Right side of the desk: the bill as one tall panel, with the bills on hold on top.
class _DeskBillPanel extends StatelessWidget {
  const _DeskBillPanel({
    required this.title,
    required this.currency,
    required this.held,
    required this.heldTotal,
    required this.onResume,
    required this.onRemoveHeld,
    required this.onHold,
    required this.child,
  });

  final String title;
  final String currency;
  final List<HeldSale> held;
  final double Function(HeldSale) heldTotal;

  /// Null while a recorded sale is on show.
  final ValueChanged<HeldSale>? onResume;
  final ValueChanged<HeldSale> onRemoveHeld;

  /// Null when there is nothing to hold.
  final VoidCallback? onHold;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.10), blurRadius: 40, offset: const Offset(0, 14))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.md, Space.xs),
          child: Row(children: [
            Expanded(child: Text(title, style: t.titleLarge?.copyWith(fontSize: 19))),
            if (onHold != null)
              TextButton.icon(
                key: const ValueKey('hold-bill'),
                onPressed: onHold,
                style: TextButton.styleFrom(foregroundColor: AppColors.slate700, backgroundColor: Colors.white, shape: const StadiumBorder(side: BorderSide(color: AppColors.hairline)), padding: const EdgeInsets.symmetric(horizontal: 14)),
                icon: const Icon(LucideIcons.pause, size: 15),
                label: const Text('Hold'),
              ),
          ]),
        ),
        if (held.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, 6),
            child: Text('${Fmt.plural(held.length, 'bill')} on hold'.toUpperCase(), style: t.labelSmall?.copyWith(color: AppColors.slate500, letterSpacing: 1.1, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ),
          SizedBox(
            height: 78,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.page),
              itemCount: held.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _HeldTile(sale: held[i], total: Fmt.money(heldTotal(held[i]), currency: currency), onTap: onResume == null ? null : () => onResume!(held[i]), onRemove: () => onRemoveHeld(held[i])),
            ),
          ),
        ],
        Expanded(child: child),
      ]),
    );
  }
}

/// One bill on hold, as a tile: who or which vehicle, how much, how long ago. A click brings it back.
class _HeldTile extends StatelessWidget {
  const _HeldTile({required this.sale, required this.total, required this.onTap, required this.onRemove});
  final HeldSale sale;
  final String total;
  final VoidCallback? onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Bill on hold, ${sale.title}, $total',
      excludeSemantics: true,
      child: Material(
        color: AppColors.infoSoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md), side: BorderSide(color: AppColors.blue.withValues(alpha: 0.25))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('held-${sale.id}'),
          onTap: onTap,
          child: SizedBox(
            width: 168,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 4, 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(sale.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: AppColors.slate900)),
                    Text(total, style: t.titleSmall?.copyWith(color: AppColors.blueDeep, fontWeight: FontWeight.w800)),
                    Text(Fmt.relative(sale.heldAt), maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: AppColors.slate500, fontSize: 11)),
                  ]),
                ),
                SizedBox(
                  width: 30,
                  height: 30,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: 'Remove this bill',
                    icon: const Icon(LucideIcons.x, size: 15, color: AppColors.slate500),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: const Text('Remove this bill?'),
                          content: Text('${sale.title} · $total. It was never recorded as a sale.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
                            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
                          ],
                        ),
                      );
                      if (ok == true) onRemove();
                    },
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desk: nobody chosen yet. The bill can be built first; the customer is one click or one scan away.
class _AddCustomerCard extends StatelessWidget {
  const _AddCustomerCard({required this.onFind, this.onScan, this.onGuest});
  final VoidCallback onFind;
  final VoidCallback? onScan;

  /// Bill a walk-in: no customer, no points, no messages.
  final VoidCallback? onGuest;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    // One card, two buttons: find (mobile, vehicle or name; F2) and scan the customer's QR.
    // The card itself opens the search too, as does "Add the customer" under the total.
    return SurfaceCard(
      key: const ValueKey('desk-add-customer'),
      onTap: onFind,
      padding: const EdgeInsets.all(Space.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const IconBox(LucideIcons.userRoundSearch, size: 44, radius: 14, color: AppColors.blueDeep),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Who is paying?', style: t.titleSmall?.copyWith(fontSize: 15)),
              const SizedBox(height: 2),
              Text('Find them by mobile, vehicle or name, scan their QR, or bill a walk-in guest.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
            ]),
          ),
        ]),
        const SizedBox(height: Space.md),
        // Narrow panel: Scan and Guest shrink to icons so the three never overflow.
        LayoutBuilder(builder: (context, box) {
          final compact = box.maxWidth < 440;
          final side = OutlinedButton.styleFrom(minimumSize: const Size(44, 44), padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14), shape: const StadiumBorder(), foregroundColor: AppColors.slate800, side: const BorderSide(color: AppColors.slate200));
          return Row(children: [
            Expanded(
              child: FilledButton(
                key: const ValueKey('desk-find-customer'),
                onPressed: onFind,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 14), shape: const StadiumBorder(), backgroundColor: AppColors.slate900),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(LucideIcons.search, size: 16),
                  const SizedBox(width: 8),
                  const Flexible(child: Text('Find customer', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(5)),
                    child: const Text('F2', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ]),
              ),
            ),
            if (onScan != null) ...[
              const SizedBox(width: Space.sm),
              Tooltip(
                message: 'Scan customer QR',
                child: compact
                    ? OutlinedButton(key: const ValueKey('desk-scan-customer'), onPressed: onScan, style: side, child: const Icon(LucideIcons.scanLine, size: 17))
                    : OutlinedButton.icon(key: const ValueKey('desk-scan-customer'), onPressed: onScan, style: side, icon: const Icon(LucideIcons.scanLine, size: 17), label: const Text('Scan QR')),
              ),
            ],
            if (onGuest != null) ...[
              const SizedBox(width: Space.sm),
              Tooltip(
                message: 'Walk-in guest: bill only, no points or messages',
                child: compact
                    ? OutlinedButton(key: const ValueKey('desk-guest'), onPressed: onGuest, style: side, child: const Icon(LucideIcons.userRound, size: 17))
                    : OutlinedButton.icon(key: const ValueKey('desk-guest'), onPressed: onGuest, style: side, icon: const Icon(LucideIcons.userRound, size: 17), label: const Text('Guest')),
              ),
            ],
          ]);
        }),      ]),
    );
  }
}
