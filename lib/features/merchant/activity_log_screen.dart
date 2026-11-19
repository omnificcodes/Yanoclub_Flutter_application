import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/activity.dart';
import '../discovery/discovery_widgets.dart';
import '../auth/session_controller.dart';

/// Shop → Activity log: everything done in the shop's account, by whom and from
/// where, newest first, with the before/after of every change. Owner only.
class ActivityLogScreen extends ConsumerStatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  ConsumerState<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends ConsumerState<ActivityLogScreen> {
  final _search = TextEditingController();
  final _debounce = Debouncer();
  final _scroll = ScrollController();
  final List<AuditEvent> _items = [];
  ActivityPage? _page;
  bool _loading = true;
  bool _more = false;
  Object? _error;
  String? _group;
  ActivityActor? _actor;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    final request = ++_request;
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final p = await ref.read(merchantRepositoryProvider)!.activity(q: _search.text, group: _group, actorId: _actor?.id);
      if (!mounted || request != _request) return;
      setState(() { _page = p; _items..clear()..addAll(p.items); _loading = false; _error = null; });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    final p = _page;
    if (_more || _loading || p == null || !p.hasMore) return;
    final request = _request;
    setState(() => _more = true);
    try {
      final n = await ref.read(merchantRepositoryProvider)!.activity(page: p.page + 1, q: _search.text, group: _group, actorId: _actor?.id);
      if (!mounted || request != _request) return;
      setState(() { _page = n; _items.addAll(n.items); });
    } catch (_) {} finally {
      if (mounted) setState(() => _more = false);
    }
  }

  void _pickGroup(String? g) {
    if (g == _group) return;
    Haptics.select();
    setState(() => _group = g);
    _load();
  }

  Future<void> _pickActor() async {
    final actors = _page?.actors ?? const [];
    final picked = await showAppSheet<Object>(
      context,
      child: Builder(builder: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.md), child: Text('Who did it', style: t.headlineSmall)),
          ListTile(
            leading: const IconBox(LucideIcons.users, size: 36),
            title: const Text('Everyone'),
            trailing: _actor == null ? const Icon(LucideIcons.check, color: AppColors.blue) : null,
            onTap: () => Navigator.pop(ctx, 'all'),
          ),
          for (final a in actors)
            ListTile(
              leading: Avatar(name: a.name, size: 36, radius: 10),
              title: Text(a.name),
              subtitle: Text('${_actorTypeLabel(a.type)} · ${Fmt.plural(a.count, 'action')}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
              trailing: _actor?.id == a.id ? const Icon(LucideIcons.check, color: AppColors.blue) : null,
              onTap: () => Navigator.pop(ctx, a),
            ),
          const SizedBox(height: Space.md),
        ]);
      }),
    );
    if (picked == null || !mounted) return;
    setState(() => _actor = picked is ActivityActor ? picked : null);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final page = _page;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity log'),
        actions: [
          IconButton(
            tooltip: 'Who did it',
            icon: Icon(LucideIcons.userRoundSearch, color: _actor == null ? null : AppColors.blueDeep),
            onPressed: page == null || page.actors.isEmpty ? null : _pickActor,
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.sm),
          child: SearchField(controller: _search, hint: 'Search by name, sale, item…', onChanged: (_) { setState(() {}); _debounce(_load); }, onClear: () { _search.clear(); _load(); }),
        ),
        if (page != null && page.ready)
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.page),
              children: [
                _GroupChip(label: 'All', selected: _group == null, onTap: () => _pickGroup(null)),
                for (final g in page.groups.where((g) => g.count > 0 || g.key == _group))
                  Padding(
                    padding: const EdgeInsets.only(left: Space.sm),
                    child: _GroupChip(label: g.label, count: g.count, icon: _groupIcon(g.key), selected: _group == g.key, onTap: () => _pickGroup(_group == g.key ? null : g.key)),
                  ),
              ],
            ),
          ),
        if (_actor != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, 0),
            child: Row(children: [
              Expanded(child: Text('Showing what ${_actor!.name} did', style: t.bodySmall?.copyWith(color: AppColors.slate600, fontWeight: FontWeight.w600))),
              TextButton(onPressed: () { setState(() => _actor = null); _load(); }, child: const Text('Everyone')),
            ]),
          ),
        const SizedBox(height: Space.xs),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.blue,
            onRefresh: () => _load(silent: page != null),
            child: _loading
                ? const SkeletonList(count: 8, height: 64)
                : _error != null
                    ? ListView(children: [ErrorState(error: _error!, onRetry: _load)])
                    : page != null && !page.ready
                        ? ListView(children: const [EmptyState(icon: LucideIcons.history, title: 'Setting up', message: 'The activity log is being switched on for your shop. Check back shortly.')])
                        : _items.isEmpty
                            ? ListView(children: [
                                EmptyState(
                                  icon: LucideIcons.history,
                                  title: _search.text.isNotEmpty || _group != null || _actor != null ? 'Nothing matches' : 'Nothing yet',
                                  message: _search.text.isNotEmpty || _group != null || _actor != null ? 'Try another search or filter.' : 'Sales, edits, settings changes and sign-ins will show up here as they happen.',
                                ),
                              ])
                            : _list(),
          ),
        ),
      ]),
    );
  }

  Widget _list() {
    // Day headers between rows.
    final rows = <Widget>[];
    DateTime? day;
    for (final e in _items) {
      final d = e.at?.toLocal();
      final key = d == null ? null : DateTime(d.year, d.month, d.day);
      if (key != day) {
        day = key;
        rows.add(Padding(
          padding: EdgeInsets.fromLTRB(4, rows.isEmpty ? Space.sm : Space.xl, 4, Space.sm),
          child: Text(_dayLabel(key), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.slate500, letterSpacing: 1.2, fontSize: 10.5, fontWeight: FontWeight.w800)),
        ));
      }
      rows.add(Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: ActivityEventTile(event: e, onTap: () => showActivityEventSheet(context, e))));
    }
    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
      children: [
        ...rows,
        if (_more) const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))),
      ],
    );
  }

  static String _dayLabel(DateTime? day) {
    if (day == null) return 'UNDATED';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return 'TODAY';
    if (day == today.subtract(const Duration(days: 1))) return 'YESTERDAY';
    return Fmt.date(day).toUpperCase();
  }
}

String _actorTypeLabel(String? type) => switch (type) {
      'owner' => 'Owner',
      'staff' => 'Staff',
      'customer' => 'Customer',
      'admin' => 'YanoClub admin',
      'integration' => 'Integration',
      'system' => 'System',
      _ => 'User',
    };

IconData _groupIcon(String? group) => switch (group) {
      'sales' => LucideIcons.receipt,
      'customers' => LucideIcons.users,
      'rewards' => LucideIcons.gift,
      'orders' => LucideIcons.shoppingBag,
      'catalog' => LucideIcons.package,
      'settings' => LucideIcons.settings,
      'team' => LucideIcons.userCog,
      'security' => LucideIcons.shieldCheck,
      _ => LucideIcons.activity,
    };

Color _groupColor(String? group) => switch (group) {
      'sales' => AppColors.success,
      'customers' => AppColors.blueDeep,
      'rewards' => AppColors.purple,
      'orders' => AppColors.cyan,
      'catalog' => AppColors.amber,
      'settings' => AppColors.slate600,
      'team' => AppColors.pink,
      'security' => AppColors.royal,
      _ => AppColors.slate500,
    };

/// One event in the list: what happened, who, when and how.
class ActivityEventTile extends StatelessWidget {
  const ActivityEventTile({super.key, required this.event, this.onTap});
  final AuditEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = event;
    final color = _groupColor(e.group);
    final deleted = e.verb == 'deleted';
    final failed = e.verb == 'failed';
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.md),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBox(deleted ? LucideIcons.trash2 : (failed ? LucideIcons.shieldAlert : _groupIcon(e.group)), size: 38, color: deleted || failed ? AppColors.danger : color, background: deleted || failed ? AppColors.dangerSoft : null),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.title, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.25), maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(
            [e.actorName, if (e.actorType != null && e.actorType != 'owner') _actorTypeLabel(e.actorType), Fmt.time(e.at), if (e.sourceLabel != null) e.sourceLabel!].join(' · '),
            style: t.bodySmall?.copyWith(color: AppColors.slate500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (e.changes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                for (final c in e.changes.take(3)) _ChangeChip(change: c),
                if (e.changes.length > 3) Pill('+${e.changes.length - 3} more', small: true),
              ]),
            ),
        ])),
        if (onTap != null) const Padding(padding: EdgeInsets.only(left: 6, top: 10), child: Icon(LucideIcons.chevronRight, size: 16, color: AppColors.slate300)),
      ]),
    );
  }
}

class _ChangeChip extends StatelessWidget {
  const _ChangeChip({required this.change});
  final AuditChange change;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: AppColors.slate50, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.hairline)),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: '${change.label} ', style: const TextStyle(color: AppColors.slate500)),
          TextSpan(text: change.from, style: const TextStyle(color: AppColors.slate400, decoration: TextDecoration.lineThrough)),
          const TextSpan(text: ' → ', style: TextStyle(color: AppColors.slate400)),
          TextSpan(text: change.to, style: const TextStyle(color: AppColors.slate900, fontWeight: FontWeight.w800)),
        ]),
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _GroupChip extends StatelessWidget {
  const _GroupChip({required this.label, required this.selected, required this.onTap, this.count, this.icon});
  final String label;
  final int? count;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      selected: selected,
      label: count == null ? label : '$label, $count',
      onTap: onTap,
      child: Material(
        color: selected ? AppColors.slate900 : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.slate900 : AppColors.hairline)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: selected ? Colors.white : AppColors.slate600), const SizedBox(width: 6)],
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.slate700)),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text('$count', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: selected ? Colors.white70 : AppColors.slate400)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Everything about one event: when, who, from where, and each change in full.
Future<void> showActivityEventSheet(BuildContext context, AuditEvent e) {
  return showAppSheet<void>(
    context,
    child: Builder(builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      Widget row(IconData icon, String label, String value) => Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 16, color: AppColors.slate400),
              const SizedBox(width: Space.sm),
              SizedBox(width: 72, child: Text(label, style: t.bodySmall?.copyWith(color: AppColors.slate500))),
              Expanded(child: Text(value, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600))),
            ]),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs),
          child: Row(children: [
            IconBox(_groupIcon(e.group), size: 36, color: _groupColor(e.group)),
            const SizedBox(width: Space.md),
            Expanded(child: Text(e.groupLabel, style: t.labelMedium?.copyWith(color: AppColors.slate500))),
          ]),
        ),
        const SizedBox(height: Space.sm),
        Text(e.title, style: t.titleMedium?.copyWith(height: 1.3)),
        const SizedBox(height: Space.lg),
        row(LucideIcons.clock, 'When', Fmt.dateTime(e.at)),
        row(LucideIcons.user, 'Who', '${e.actorName}${e.actorType != null ? ' · ${_actorTypeLabel(e.actorType)}' : ''}'),
        if (e.sourceLabel != null) row(LucideIcons.smartphone, 'From', e.sourceLabel! + (e.ip != null ? ' · ${e.ip}' : '')),
        if (e.customerName != null) row(LucideIcons.userRound, 'Customer', e.customerName!),
        if (e.entityType != null) row(LucideIcons.hash, 'Record', '${e.entityType} #${e.entityId ?? '?'}'),
        if (e.changes.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Text('WHAT CHANGED', style: t.labelSmall?.copyWith(color: AppColors.slate500, letterSpacing: 1.2, fontSize: 10)),
          const SizedBox(height: Space.sm),
          SurfaceCard(
            padding: EdgeInsets.zero,
            shadow: false,
            child: Column(children: [
              for (var i = 0; i < e.changes.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: AppColors.hairline, indent: Space.md, endIndent: Space.md),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.md, 10, Space.md, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 96, child: Text(e.changes[i].label, style: t.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600))),
                    Expanded(child: Text(e.changes[i].from, style: t.bodySmall?.copyWith(color: AppColors.slate400, decoration: TextDecoration.lineThrough))),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(LucideIcons.arrowRight, size: 13, color: AppColors.slate400)),
                    Expanded(child: Text(e.changes[i].to, style: t.bodySmall?.copyWith(color: AppColors.slate900, fontWeight: FontWeight.w800))),
                  ]),
                ),
              ],
            ]),
          ),
        ],
        if (e.customerId != null) ...[
          const SizedBox(height: Space.lg),
          OutlinedButton.icon(
            onPressed: () { Navigator.pop(ctx); context.push('/merchant/customers/${e.customerId}'); },
            icon: const Icon(LucideIcons.userRound, size: 16),
            label: const Text('Open customer'),
          ),
        ],
        const SizedBox(height: Space.md),
      ]);
    }),
  );
}
