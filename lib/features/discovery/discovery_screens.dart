import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/shop.dart';
import '../../shared/repositories/discovery_repository.dart';
import '../auth/session_controller.dart';
import '../customer/balances_screen.dart';
import 'discovery_providers.dart';
import 'discovery_widgets.dart';
import 'home_widgets.dart';
import 'location_controller.dart';

// ── Home ────────────────────────────────────────────────────────────────────

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partners = ref.watch(partnersProvider);
    final banners = ref.watch(homeBannersProvider);
    final offers = ref.watch(featuredOffersProvider);
    final cats = ref.watch(categoriesProvider);
    final session = ref.watch(sessionProvider).value;
    final loc = ref.watch(locationProvider);
    final t = Theme.of(context).textTheme;
    final greeting = _greeting();

    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.blue,
        edgeOffset: 120,
        onRefresh: () async {
          ref.invalidate(nearbyShopsProvider);
          ref.invalidate(featuredOffersProvider);
          ref.invalidate(categoriesProvider);
          try {
            await Future.wait([ref.read(nearbyShopsProvider.future), ref.read(featuredOffersProvider.future)]);
          } catch (_) {}
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            // ── Hero ──────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: const BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(36))),
                    child: Stack(
                      children: [
                        const Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)), child: GlowBlobs())),
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 58),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [const YanoLogo(height: 24, white: true), const Spacer(), _ProfileChip(session: session)]),
                                const SizedBox(height: Space.xxl),
                                FadeSlideIn(
                                  child: Text(
                                    session == null ? greeting : '$greeting, ${session.name.split(' ').first}',
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.headlineMedium?.copyWith(color: Colors.white, fontSize: 27),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FadeSlideIn(index: 1, child: Text('Earn rewards at the places you already love.', style: t.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.85)))),
                                if (session != null && session.isCustomer) ...[
                                  const SizedBox(height: Space.lg),
                                  const FadeSlideIn(index: 2, child: HeroBalances()),
                                ],
                                const SizedBox(height: Space.lg),
                                const FadeSlideIn(index: 2, child: LocationBar(light: true)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Search floats across the hero edge.
                  Positioned(
                    left: Space.page,
                    right: Space.page,
                    bottom: -26,
                    child: FadeSlideIn(index: 3, child: SearchField(readOnly: true, elevated: true, onTap: () => context.push('/search'))),
                  ),
                ],
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 30)),
            // ── Categories ────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: cats.maybeWhen(
                data: (c) => c.shop.isEmpty
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(title: 'What are you looking for?'),
                          CategoryTiles(categories: c.shop, showAll: true, onSelected: (s) => context.go('/explore?category=$s')),
                        ],
                      ),
                orElse: () => const SizedBox.shrink(),
              ),
            ),
            // ── Ad banners (admin managed; hidden when there are none) ─────
            SliverToBoxAdapter(
              child: banners.maybeWhen(
                data: (b) => b.isEmpty ? const SizedBox.shrink() : AdBannerCarousel(banners: b),
                orElse: () => const SizedBox.shrink(),
              ),
            ),
            if (session == null) const SliverToBoxAdapter(child: HowItWorksStrip()),
            // ── Our partners ──────────────────────────────────────────────
            SliverToBoxAdapter(
              child: SectionHeader(
                title: 'Our partners',
                subtitle: loc.hasPoint ? 'Shops on YanoClub, closest first' : 'Shops where your YanoClub QR earns rewards',
                actionLabel: 'See all',
                onAction: () => context.go('/explore'),
              ),
            ),
            SliverToBoxAdapter(
              child: partners.when(
                loading: () => const PartnersSkeleton(),
                error: (e, _) => Padding(padding: const EdgeInsets.symmetric(horizontal: Space.page), child: InlineError(error: e, onRetry: () => ref.invalidate(partnersProvider))),
                data: (list) => list.isEmpty
                    ? const EmptyState(icon: LucideIcons.store, title: 'Partners coming soon', message: 'Shops near you are joining YanoClub. Check back shortly.', compact: true)
                    : PartnersGrid(shops: list.take(4).toList(), total: list.length, onViewAll: () => context.go('/explore')),
              ),
            ),
            // ── Offers ────────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: offers.maybeWhen(
                data: (p) => p.items.isEmpty
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SectionHeader(title: 'Offers right now', subtitle: 'Fresh from shops on YanoClub', actionLabel: 'All offers', onAction: () => context.go('/offers')),
                          SizedBox(
                            height: 200,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: Space.page),
                              itemCount: p.items.length,
                              separatorBuilder: (_, __) => const SizedBox(width: Space.md),
                              itemBuilder: (_, i) => OfferCard(offer: p.items[i], width: 290, height: 200, index: i),
                            ),
                          ),
                        ],
                      ),
                loading: () => Padding(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.xxl, Space.page, 0),
                  child: Row(children: const [Expanded(child: SkeletonCard(height: 180)), SizedBox(width: Space.md), Expanded(child: SkeletonCard(height: 180))]),
                ),
                orElse: () => const SizedBox.shrink(),
              ),
            ),
            SliverToBoxAdapter(
              child: session == null
                  ? Padding(padding: const EdgeInsets.fromLTRB(Space.page, Space.xxxl, Space.page, 0), child: _JoinCard(t: t))
                  : const SizedBox.shrink(),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ),
    );
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

class _ProfileChip extends StatelessWidget {
  const _ProfileChip({this.session});
  final dynamic session;

  @override
  Widget build(BuildContext context) {
    final name = session?.name as String?;
    return PressScale(
      onTap: () => session == null ? context.push('/auth') : context.go('/profile'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white.withValues(alpha: 0.35))),
        child: Row(children: [
          session == null ? const Icon(LucideIcons.circleUser, color: Colors.white, size: 22) : Avatar(url: session.avatar as String?, name: name, size: 24, radius: 12),
          const SizedBox(width: 8),
          Text(session == null ? 'Sign in' : (name ?? '').split(' ').first, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
        ]),
      ),
    );
  }
}

class _JoinCard extends StatelessWidget {
  const _JoinCard({required this.t});
  final TextTheme t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.xxl),
      decoration: BoxDecoration(color: AppColors.slate900, borderRadius: BorderRadius.circular(Radii.xl)),
      child: Stack(children: [
        const Positioned(right: -30, top: -30, child: Opacity(opacity: 0.12, child: Icon(LucideIcons.sparkles, size: 150, color: AppColors.mint))),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Pill('Free to join', color: Color(0x3305D4A0), textColor: AppColors.mint, icon: LucideIcons.sparkles),
            const SizedBox(height: Space.md),
            Text('One account.\nRewards at every shop.', style: t.headlineSmall?.copyWith(color: Colors.white, height: 1.15)),
            const SizedBox(height: 8),
            Text('Points, stamps and scratch cards wherever you see YanoClub.', style: t.bodyMedium?.copyWith(color: Colors.white60)),
            const SizedBox(height: Space.xl),
            GradientButton(label: 'Join with mobile number', icon: LucideIcons.smartphone, onPressed: () => context.push('/auth'), height: 50),
          ],
        ),
      ]),
    );
  }
}

// ── Explore ─────────────────────────────────────────────────────────────────

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key, this.initialCategory, this.initialQuery});
  final String? initialCategory;
  final String? initialQuery;
  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _debounce = Debouncer();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 500) ref.read(shopListProvider.notifier).loadMore();
    });
    final cat = widget.initialCategory;
    final q = widget.initialQuery;
    if ((cat != null && cat.isNotEmpty) || (q != null && q.isNotEmpty)) {
      _search.text = q ?? '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final n = ref.read(shopListProvider.notifier);
        n.load(ref.read(shopListProvider).query.copyWith(category: cat, clearCategory: cat == null || cat.isEmpty, q: q, page: 1));
      });
    }
  }

  @override
  void didUpdateWidget(covariant ExploreScreen old) {
    super.didUpdateWidget(old);
    if (old.initialCategory != widget.initialCategory && widget.initialCategory != null) {
      ref.read(shopListProvider.notifier).setCategory(widget.initialCategory!.isEmpty ? null : widget.initialCategory);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    _debounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(shopListProvider);
    final cats = ref.watch(categoriesProvider).value;
    final loc = ref.watch(locationProvider);
    final t = Theme.of(context).textTheme;

    final filtered = (s.query.category != null) || _search.text.trim().isNotEmpty;
    final selectedCat = cats?.shop.where((c) => c.slug == s.query.category).firstOrNull;
    final sort = s.query.sort ?? (loc.hasPoint ? 'distance' : 'newest');

    void clearFilters() {
      _search.clear();
      setState(() {});
      ref.read(shopListProvider.notifier).load(ref.read(shopListProvider).query.copyWith(q: '', clearCategory: true, page: 1));
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.blue,
        edgeOffset: 140,
        onRefresh: () => ref.read(shopListProvider.notifier).refresh(),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            // ── Header: title, location, search floating over the edge ────
            SliverToBoxAdapter(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    decoration: const BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(30))),
                    child: Stack(children: [
                      const Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)), child: GlowBlobs())),
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, 44),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Explore', style: t.headlineMedium?.copyWith(color: Colors.white, fontSize: 26)),
                                const SizedBox(height: 2),
                                Text(
                                  s.loading ? 'Finding shops…' : '${Fmt.plural(s.total, 'shop')}${selectedCat != null ? ' · ${selectedCat.label}' : ''}',
                                  style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ])),
                              const SizedBox(width: Space.sm),
                              Container(
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: Colors.white24)),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: const LocationBar(light: true),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                  Positioned(
                    left: Space.page,
                    right: Space.page,
                    bottom: -26,
                    child: SearchField(
                      controller: _search,
                      elevated: true,
                      onChanged: (v) {
                        setState(() {});
                        _debounce(() => ref.read(shopListProvider.notifier).search(v));
                      },
                      onClear: () {
                        _search.clear();
                        setState(() {});
                        ref.read(shopListProvider.notifier).search('');
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
            // ── Location prompt (only here, only until a point is known) ──
            if (!loc.hasPoint)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.md),
                  child: _LocationPrompt(status: loc.status),
                ),
              ),
            // ── Categories ────────────────────────────────────────────────
            if (cats != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: CategoryChips(categories: cats.shop, selected: s.query.category, onSelected: (c) => ref.read(shopListProvider.notifier).setCategory(c)),
                ),
              ),
            // ── Sort pills ────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.md),
                child: Row(children: [
                  Text('Sort', style: t.labelMedium?.copyWith(color: AppColors.slate500)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SortPills(
                      value: sort,
                      distanceEnabled: loc.hasPoint,
                      onChanged: (v) => ref.read(shopListProvider.notifier).setSort(v),
                      onNeedLocation: () => showLocationSheet(context, ref),
                    ),
                  ),
                  if (filtered)
                    TextButton(
                      onPressed: clearFilters,
                      style: TextButton.styleFrom(minimumSize: const Size(0, 32), padding: const EdgeInsets.symmetric(horizontal: 8), foregroundColor: AppColors.blue),
                      child: const Text('Clear'),
                    ),
                ]),
              ),
            ),
            // ── Results ───────────────────────────────────────────────────
            if (s.loading)
              const SliverToBoxAdapter(child: SkeletonList(count: 5, padding: EdgeInsets.symmetric(horizontal: Space.page)))
            else if (s.error != null)
              SliverFillRemaining(hasScrollBody: false, child: ErrorState(error: s.error!, onRetry: () => ref.read(shopListProvider.notifier).refresh()))
            else if (s.items.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: _NoShopsState(filtered: filtered, onClear: clearFilters))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                sliver: SliverList.separated(
                  itemCount: s.items.length + (s.hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                  itemBuilder: (_, i) => i < s.items.length
                      ? ShopCard(shop: s.items[i], index: i < 8 ? i : 0)
                      : const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Nearest / Newest / A–Z as a single segmented control. "Nearest" without a
/// location opens the location sheet instead of silently doing nothing.
class _SortPills extends StatelessWidget {
  const _SortPills({required this.value, required this.onChanged, required this.distanceEnabled, required this.onNeedLocation});
  final String value;
  final ValueChanged<String> onChanged;
  final bool distanceEnabled;
  final VoidCallback onNeedLocation;

  @override
  Widget build(BuildContext context) {
    const options = [('distance', 'Nearest', LucideIcons.navigation), ('newest', 'Newest', LucideIcons.sparkles), ('name', 'A–Z', LucideIcons.arrowDownAZ)];
    return Container(
      height: 36,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.hairline)),
      padding: const EdgeInsets.all(3),
      child: Row(children: [
        for (final o in options)
          Expanded(
            child: Semantics(
              button: true,
              selected: value == o.$1,
              label: 'Sort by ${o.$2}',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.pill),
                onTap: () {
                  Haptics.select();
                  if (o.$1 == 'distance' && !distanceEnabled) {
                    onNeedLocation();
                  } else {
                    onChanged(o.$1);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  decoration: BoxDecoration(color: value == o.$1 ? AppColors.slate900 : Colors.transparent, borderRadius: BorderRadius.circular(Radii.pill)),
                  alignment: Alignment.center,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(o.$3, size: 13, color: value == o.$1 ? Colors.white : (o.$1 == 'distance' && !distanceEnabled ? AppColors.slate300 : AppColors.slate500)),
                    const SizedBox(width: 5),
                    Text(o.$2, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: value == o.$1 ? Colors.white : (o.$1 == 'distance' && !distanceEnabled ? AppColors.slate400 : AppColors.slate700))),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Compact "turn on location" card for Explore. Explains the benefit, offers the
/// sheet (current location or pick a city), and names the state when blocked.
class _LocationPrompt extends ConsumerWidget {
  const _LocationPrompt({required this.status});
  final LocationStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final blocked = status == LocationStatus.deniedForever || status == LocationStatus.serviceOff;
    final asking = status == LocationStatus.asking;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [AppColors.blue.withValues(alpha: 0.08), AppColors.mint.withValues(alpha: 0.10)]),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.18)),
      ),
      child: Row(children: [
        const IconBox(LucideIcons.navigation, color: AppColors.blueDeep),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(blocked ? 'Location is off for YanoClub' : 'See shops closest to you', style: t.titleSmall),
          Text(
            switch (status) {
              LocationStatus.deniedForever => 'Turn it on in Settings, or pick a city.',
              LocationStatus.serviceOff => 'Switch on location services, or pick a city.',
              LocationStatus.unavailable => 'We could not find you. Try again or pick a city.',
              _ => 'Sort by distance with your location, or pick a city.',
            },
            style: t.bodySmall?.copyWith(color: AppColors.slate500),
          ),
        ])),
        const SizedBox(width: Space.sm),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.slate900, minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
          onPressed: asking ? null : () => showLocationSheet(context, ref),
          child: Text(asking ? 'Finding…' : (blocked ? 'Pick a city' : 'Turn on')),
        ),
      ]),
    );
  }
}

/// Explore with nothing to show: soft illustration, the reason, one action.
class _NoShopsState extends StatelessWidget {
  const _NoShopsState({required this.filtered, required this.onClear});
  final bool filtered;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xxl, Space.lg, Space.xxl, 120),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 200,
              height: 160,
              child: Stack(alignment: Alignment.center, children: [
                Container(width: 140, height: 140, decoration: const BoxDecoration(color: Color(0xFFEAF5FE), shape: BoxShape.circle)),
                Container(width: 96, height: 96, decoration: const BoxDecoration(color: Color(0xFFD6ECFC), shape: BoxShape.circle)),
                Icon(LucideIcons.store, size: 52, color: AppColors.blue.withValues(alpha: 0.75)),
                Positioned(right: 14, top: 10, child: Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFFFF4E0), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white, width: 2)), child: const Icon(LucideIcons.search, size: 18, color: Color(0xFFE5A23A)))),
                Positioned(left: 10, bottom: 14, child: Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFFE6FAF3), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white, width: 2)), child: const Icon(LucideIcons.mapPin, size: 18, color: Color(0xFF2BB98A)))),
              ]),
            ),
          ),
          const SizedBox(height: Space.lg),
          Text(filtered ? 'No shops match' : 'No shops here yet', textAlign: TextAlign.center, style: t.titleLarge),
          const SizedBox(height: Space.sm),
          Text(
            filtered ? 'Try a different word, or clear the category to see every shop.' : 'Shops near you are joining YanoClub. Try another area for now.',
            textAlign: TextAlign.center,
            style: t.bodyMedium?.copyWith(color: AppColors.slate500, height: 1.45),
          ),
          const SizedBox(height: Space.xl),
          if (filtered) OutlinedButton.icon(onPressed: onClear, icon: const Icon(LucideIcons.x, size: 18), label: const Text('Clear filters')),
        ]),
      ),
    );
  }
}

// ── Search (full screen) ───────────────────────────────────────────────────

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _c = TextEditingController();
  final _debounce = Debouncer();
  Paged<Shop>? _shops;
  Paged<Offer>? _offers;
  bool _loading = false;
  Object? _error;

  @override
  void dispose() {
    _c.dispose();
    _debounce.dispose();
    super.dispose();
  }

  Future<void> _run(String q) async {
    if (q.trim().length < 2) {
      setState(() { _shops = null; _offers = null; _error = null; _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    final repo = ref.read(discoveryRepositoryProvider);
    final loc = ref.read(locationProvider);
    try {
      final results = await Future.wait([
        repo.shops(ShopQuery(q: q, lat: loc.latitude, lng: loc.longitude, perPage: 10)),
        repo.offers(q: q, perPage: 10),
      ]);
      if (!mounted || _c.text != q) return;
      setState(() { _shops = results[0] as Paged<Shop>; _offers = results[1] as Paged<Offer>; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = _c.text.trim();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: Space.page),
          child: SearchField(controller: _c, autofocus: true, onChanged: (v) { setState(() {}); _debounce(() => _run(v)); }, onClear: () { _c.clear(); _run(''); }),
        ),
      ),
      body: Builder(builder: (_) {
        if (q.length < 2) {
          return const EmptyState(icon: LucideIcons.search, title: 'Search YanoClub', message: 'Shops, cafes, salons, offers — type at least 2 letters.');
        }
        if (_loading && _shops == null) return const SkeletonList(count: 4);
        if (_error != null) return ErrorState(error: _error!, onRetry: () => _run(q));
        final shops = _shops?.items ?? const <Shop>[];
        final offers = _offers?.items ?? const <Offer>[];
        if (shops.isEmpty && offers.isEmpty) return EmptyState(icon: LucideIcons.searchX, title: 'Nothing for "$q"', message: 'Check the spelling or try a broader word.');
        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, 120),
          children: [
            if (shops.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: Text('Shops', style: t.titleMedium)),
              for (final s in shops) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: ShopCard(shop: s, compact: true)),
              if ((_shops?.total ?? 0) > shops.length)
                TextButton(onPressed: () => context.go('/explore?q=${Uri.encodeComponent(q)}'), child: Text('See all ${_shops!.total} shops')),
            ],
            if (offers.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.only(top: Space.md, bottom: Space.sm), child: Text('Offers', style: t.titleMedium)),
              for (final o in offers) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: _OfferRow(offer: o)),
            ],
          ],
        );
      }),
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({required this.offer});
  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: () => context.push('/offers/${offer.id}'),
      child: Row(children: [
        NetImage(url: offer.image, width: 64, height: 64, fallbackIcon: LucideIcons.badgePercent),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(offer.title, style: t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(offer.businessName ?? '', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ])),
        const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
      ]),
    );
  }
}

// ── Offers tab ──────────────────────────────────────────────────────────────

class OffersScreen extends ConsumerStatefulWidget {
  const OffersScreen({super.key});
  @override
  ConsumerState<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends ConsumerState<OffersScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _debounce = Debouncer();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 500) ref.read(offerListProvider.notifier).loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    _debounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(offerListProvider);
    // Only categories that actually hold offers (plus the selected one, so a
    // filter never disappears from under the user).
    final cats = (ref.watch(categoriesProvider).value?.offer ?? const <OfferCategory>[]).where((c) => c.hasOffers || c.id == s.categoryId).toList();
    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            label: Text(label),
            selected: selected,
            onSelected: (_) => onTap(),
            labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(color: selected ? Colors.white : AppColors.slate700, fontWeight: selected ? FontWeight.w700 : FontWeight.w600),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Offers')),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.read(offerListProvider.notifier).load(),
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, Space.md),
                child: SearchField(
                  controller: _search,
                  hint: 'Search offers',
                  onChanged: (v) { setState(() {}); _debounce(() => ref.read(offerListProvider.notifier).search(v)); },
                  onClear: () { _search.clear(); setState(() {}); ref.read(offerListProvider.notifier).search(''); },
                ),
              ),
            ),
            if (cats.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Space.page),
                    children: [
                      chip('All', s.categoryId == null, () => ref.read(offerListProvider.notifier).setCategory(null)),
                      for (final c in cats)
                        chip(c.name, s.categoryId == c.id, () => ref.read(offerListProvider.notifier).setCategory(s.categoryId == c.id ? null : c.id)),
                    ],
                  ),
                ),
              ),
            if (s.loading)
              const SliverToBoxAdapter(child: SkeletonList(count: 3, height: 230))
            else if (s.error != null)
              SliverFillRemaining(hasScrollBody: false, child: ErrorState(error: s.error!, onRetry: () => ref.read(offerListProvider.notifier).load()))
            else if (s.items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: NoOffersState(
                  filtered: s.categoryId != null || (s.q?.isNotEmpty ?? false),
                  onShowAll: () {
                    _search.clear();
                    setState(() {});
                    final n = ref.read(offerListProvider.notifier);
                    n.search('');
                    n.setCategory(null);
                  },
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, 120),
                sliver: SliverList.separated(
                  itemCount: s.items.length + (s.hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: Space.lg),
                  itemBuilder: (_, i) => i < s.items.length ? OfferCard(offer: s.items[i]) : const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Offer detail ────────────────────────────────────────────────────────────

class OfferDetailScreen extends ConsumerWidget {
  const OfferDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(offerDetailProvider(id));
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: offer.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorState(error: e, onRetry: () => ref.invalidate(offerDetailProvider(id)))),
        data: (o) => CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 260,
              pinned: true,
              backgroundColor: Colors.white,
              leading: _RoundButton(icon: LucideIcons.arrowLeft, onTap: () => context.pop()),
              actions: [
                _RoundButton(
                  icon: LucideIcons.share2,
                  onTap: () => SharePlus.instance.share(ShareParams(text: '${o.title} at ${o.businessName ?? 'a YanoClub shop'} — ${AppConfig.webBaseUrl}/offers')),
                ),
                const SizedBox(width: 8),
              ],
              flexibleSpace: FlexibleSpaceBar(background: OfferArtwork(offer: o)),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(Space.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.title, style: t.headlineSmall),
                    const SizedBox(height: Space.md),
                    if (o.businessId != null)
                      SurfaceCard(
                        padding: const EdgeInsets.all(Space.md),
                        onTap: () => context.push('/shops/${o.businessId}'),
                        child: Row(children: [
                          Avatar(url: o.businessLogo, name: o.businessName, size: 44),
                          const SizedBox(width: Space.md),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(o.businessName ?? 'Shop', style: t.titleSmall),
                            Text(o.businessCategoryLabel ?? 'View shop & rewards', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                          ])),
                          const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        ]),
                      ),
                    const SizedBox(height: Space.xl),
                    if (o.description != null && o.description!.isNotEmpty) ...[
                      Text('About this offer', style: t.titleMedium),
                      const SizedBox(height: Space.sm),
                      Text(o.description!, style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
                      const SizedBox(height: Space.xl),
                    ],
                    Container(
                      padding: const EdgeInsets.all(Space.md),
                      decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(Radii.md)),
                      child: Row(children: [
                        const Icon(LucideIcons.info, size: 18, color: AppColors.blueDeep),
                        const SizedBox(width: Space.sm),
                        Expanded(child: Text('Show this offer at the counter. Availability and terms are decided by the shop.', style: t.bodySmall?.copyWith(color: AppColors.slate700))),
                      ]),
                    ),
                    if (o.createdAt != null) Padding(padding: const EdgeInsets.only(top: Space.md), child: Text('Posted ${Fmt.date(o.createdAt)}', style: t.bodySmall?.copyWith(color: AppColors.slate400))),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.white.withValues(alpha: 0.92),
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 38, height: 38, child: Icon(icon, size: 19, color: AppColors.slate900))),
      ),
    );
  }
}

/// Exposed for the shop detail header.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => _RoundButton(icon: icon, onTap: onTap);
}

/// Three-step explainer for guests: what YanoClub is, in one glance.
class HowItWorksStrip extends StatelessWidget {
  const HowItWorksStrip({super.key});

  static const _steps = [
    (LucideIcons.search, 'Find a shop', 'Cafes, salons, stores near you'),
    (LucideIcons.qrCode, 'Show your QR', 'One code works at every shop'),
    (LucideIcons.gift, 'Earn rewards', 'Points, stamps and surprises'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page, Space.xl, Space.page, 0),
      child: FadeSlideIn(
        index: 2,
        child: Semantics(
          label: 'How YanoClub works: find a shop, show your QR, earn rewards.',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.lg), border: Border.all(color: AppColors.hairline)),
            child: Row(children: [
              for (var i = 0; i < _steps.length; i++) ...[
                if (i > 0) Container(width: 1, height: 36, color: AppColors.hairline, margin: const EdgeInsets.symmetric(horizontal: 8)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(width: 22, height: 22, alignment: Alignment.center, decoration: BoxDecoration(color: AppColors.blue.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(7)), child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.blueDeep))),
                      const SizedBox(width: 6),
                      Icon(_steps[i].$1, size: 15, color: AppColors.slate600),
                    ]),
                    const SizedBox(height: 6),
                    Text(_steps[i].$2, style: t.labelLarge?.copyWith(fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(_steps[i].$3, style: t.bodySmall?.copyWith(color: AppColors.slate500, fontSize: 10.5, height: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
/// Empty Offers tab: a soft illustration made of large, light-tinted vector
/// icons, a friendly message, and the next useful action.
class NoOffersState extends StatelessWidget {
  const NoOffersState({super.key, required this.filtered, required this.onShowAll});

  /// True when a category or search is narrowing the list.
  final bool filtered;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xxl, Space.lg, Space.xxl, 120),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FadeSlideIn(
            child: ExcludeSemantics(
              child: SizedBox(
                width: 220,
                height: 190,
                child: Stack(alignment: Alignment.center, children: [
                  Container(width: 168, height: 168, decoration: const BoxDecoration(color: Color(0xFFEAF5FE), shape: BoxShape.circle)),
                  Container(width: 118, height: 118, decoration: const BoxDecoration(color: Color(0xFFD6ECFC), shape: BoxShape.circle)),
                  Icon(LucideIcons.badgePercent, size: 64, color: AppColors.blue.withValues(alpha: 0.75)),
                  const Positioned(left: 6, top: 22, child: _FloatTile(icon: LucideIcons.gift, bg: Color(0xFFE6FAF3), fg: Color(0xFF2BB98A))),
                  const Positioned(right: 4, top: 8, child: _FloatTile(icon: LucideIcons.tag, bg: Color(0xFFFFF4E0), fg: Color(0xFFE5A23A), size: 40)),
                  const Positioned(right: 14, bottom: 14, child: _FloatTile(icon: LucideIcons.sparkles, bg: Color(0xFFF1EBFF), fg: Color(0xFF8B6CF0))),
                  const Positioned(left: 22, bottom: 6, child: _FloatTile(icon: LucideIcons.ticket, bg: Color(0xFFFFEBEF), fg: Color(0xFFE76A86), size: 38)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: Space.xl),
          Text(filtered ? 'Nothing in this category yet' : 'No offers right now', textAlign: TextAlign.center, style: t.titleLarge),
          const SizedBox(height: Space.sm),
          Text(
            filtered ? 'Try another category, or see every offer from shops on YanoClub.' : 'Shops post discounts and freebies here. Meanwhile, explore shops near you and start collecting points.',
            textAlign: TextAlign.center,
            style: t.bodyMedium?.copyWith(color: AppColors.slate500, height: 1.45),
          ),
          const SizedBox(height: Space.xl),
          filtered
              ? OutlinedButton.icon(onPressed: onShowAll, icon: const Icon(LucideIcons.layoutGrid, size: 18), label: const Text('Show all offers'))
              : OutlinedButton.icon(onPressed: () => context.go('/explore'), icon: const Icon(LucideIcons.compass, size: 18), label: const Text('Explore shops')),
        ]),
      ),
    );
  }
}

class _FloatTile extends StatelessWidget {
  const _FloatTile({required this.icon, required this.bg, required this.fg, this.size = 44});
  final IconData icon;
  final Color bg;
  final Color fg;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Icon(icon, size: size * 0.48, color: fg),
    );
  }
}
