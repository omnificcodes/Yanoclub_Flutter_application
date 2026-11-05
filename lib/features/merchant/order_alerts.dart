import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shared/models/shop_order.dart';
import '../auth/session_controller.dart';

/// New online orders announce themselves while the merchant app is open: a chime,
/// a banner over whatever tab is showing, and a count on the Orders tab.
///
/// The app asks the server every [orderPulseIntervalProvider] (the same light
/// "pulse" the web dashboard polls). A closed or backgrounded app is told by a push
/// notification instead (core/push), and the shop gets an email for every new order.

/// Plays the new-order sound. Swapped for a silent fake in tests.
abstract class OrderAlertPlayer {
  Future<void> play();
}

class AssetOrderAlertPlayer implements OrderAlertPlayer {
  AudioPlayer? _player;

  @override
  Future<void> play() async {
    Haptics.success();
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(AssetSource('sounds/new_order.wav'), volume: 1);
    } catch (_) {
      // No audio device, or a browser that has not seen a tap yet: the banner still shows.
    }
  }
}

final orderAlertPlayerProvider = Provider<OrderAlertPlayer>((ref) => AssetOrderAlertPlayer());

/// How often the app checks for new orders.
final orderPulseIntervalProvider = Provider<Duration>((ref) => const Duration(seconds: 20));

class OrderPulseState {
  const OrderPulseState({this.pulse = OrderPulse.empty, this.alert, this.changes = 0});
  final OrderPulse pulse;

  /// A new order that has not been acknowledged yet (drives the banner).
  final OrderPulse? alert;

  /// Goes up whenever the shop's orders changed on the server; the Orders list reloads on it.
  final int changes;

  /// Orders waiting for the shop to accept: the badge on the Orders tab.
  int get pending => pulse.pending;
}

class OrderPulseController extends Notifier<OrderPulseState> {
  Timer? _timer;
  int? _highestSeen;
  bool _busy = false;
  bool _paused = false;

  @override
  OrderPulseState build() {
    final repo = ref.watch(merchantRepositoryProvider);
    final every = ref.watch(orderPulseIntervalProvider);
    _timer?.cancel();
    _highestSeen = null;
    ref.onDispose(() => _timer?.cancel());
    if (repo == null) return const OrderPulseState();

    _timer = Timer.periodic(every, (_) => check());
    Future.microtask(check);
    return const OrderPulseState();
  }

  /// The app went to the background (true) or came back (false).
  void setPaused(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    if (!paused) check();
  }

  /// Ask the server now. Safe to call often: overlapping calls collapse into one.
  Future<void> check() async {
    if (_busy || _paused || !ref.mounted) return;
    final repo = ref.read(merchantRepositoryProvider);
    if (repo == null) return;
    _busy = true;
    try {
      final pulse = await repo.orderPulse();
      if (!ref.mounted) return;
      final before = _highestSeen;
      _highestSeen = before == null ? pulse.latestId : math.max(before, pulse.latestId);

      // The first answer only sets the baseline: orders that were already waiting when the
      // app opened show on the badge, without a chime.
      final isNew = before != null && pulse.latestId > before && pulse.pending > 0;
      final old = state.pulse;
      final changed = before != null && (pulse.latestId != old.latestId || pulse.pending != old.pending || pulse.open != old.open);
      state = OrderPulseState(pulse: pulse, alert: isNew ? pulse : state.alert, changes: changed ? state.changes + 1 : state.changes);
      if (isNew) unawaited(ref.read(orderAlertPlayerProvider).play());
    } catch (_) {
      // Offline, or a server without the orders API yet: stay quiet and try again next tick.
    } finally {
      _busy = false;
    }
  }

  void dismissAlert() {
    if (state.alert == null) return;
    state = OrderPulseState(pulse: state.pulse, changes: state.changes);
  }
}

/// Lives only while the merchant shell is on screen: leaving it stops the checks.
final orderPulseProvider = NotifierProvider.autoDispose<OrderPulseController, OrderPulseState>(OrderPulseController.new);

/// Slides down over the merchant shell when a new order arrives.
class NewOrderBanner extends ConsumerStatefulWidget {
  const NewOrderBanner({super.key, required this.onOpen});

  /// Take the merchant to the Orders tab.
  final VoidCallback onOpen;

  @override
  ConsumerState<NewOrderBanner> createState() => _NewOrderBannerState();
}

class _NewOrderBannerState extends ConsumerState<NewOrderBanner> {
  Timer? _hide;
  OrderPulse? _shown;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _arm(OrderPulse? alert) {
    if (alert?.latestId == _shown?.latestId) return;
    _hide?.cancel();
    if (alert != null) {
      _shown = alert;
      _hide = Timer(const Duration(seconds: 12), () {
        if (mounted) ref.read(orderPulseProvider.notifier).dismissAlert();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final alert = ref.watch(orderPulseProvider.select((s) => s.alert));
    _arm(alert);
    final shown = alert ?? _shown; // keep the text while it slides away
    final t = Theme.of(context).textTheme;

    return IgnorePointer(
      ignoring: alert == null,
      child: AnimatedSlide(
        offset: alert == null ? const Offset(0, -1.4) : Offset.zero,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: alert == null ? 0 : 1,
          duration: const Duration(milliseconds: 220),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
              child: Material(
                color: Colors.transparent,
                child: shown == null
                    ? const SizedBox.shrink()
                    : Semantics(
                        liveRegion: true,
                        label: 'New order from ${shown.latestTitle ?? 'a customer'}',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            ref.read(orderPulseProvider.notifier).dismissAlert();
                            widget.onOpen();
                          },
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.sm, Space.md),
                            decoration: BoxDecoration(
                              color: AppColors.slate900,
                              borderRadius: BorderRadius.circular(Radii.lg),
                              border: Border.all(color: Colors.white12),
                              boxShadow: Shadows.floating,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(13)),
                                  child: const Icon(LucideIcons.bellRing, color: Colors.white, size: 20),
                                ),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        shown.pending > 1 ? '${shown.pending} new orders' : 'New order',
                                        style: t.labelSmall?.copyWith(color: AppColors.mint, letterSpacing: 0.6, fontWeight: FontWeight.w800),
                                      ),
                                      const SizedBox(height: 1),
                                      Text(shown.latestTitle ?? 'A customer', style: t.titleSmall?.copyWith(color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                                      if ((shown.latestText ?? '').isNotEmpty)
                                        Text(shown.latestText!, style: t.bodySmall?.copyWith(color: Colors.white70), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.pill)),
                                  child: const Text('View', style: TextStyle(color: AppColors.slate900, fontWeight: FontWeight.w800, fontSize: 12.5)),
                                ),
                                IconButton(
                                  tooltip: 'Dismiss',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(LucideIcons.x, color: Colors.white54, size: 18),
                                  onPressed: () => ref.read(orderPulseProvider.notifier).dismissAlert(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
