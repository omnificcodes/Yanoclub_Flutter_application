import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/common.dart';
import '../core/widgets/desktop.dart';
import '../features/auth/session_controller.dart';
import '../features/push/push_providers.dart';
import 'router.dart';

class YanoClubApp extends ConsumerWidget {
  const YanoClubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final router = ref.watch(routerProvider);
    ref.watch(pushTapHandlerProvider); // a tapped new-order notification opens the Orders tab

    return MaterialApp.router(
      title: 'YanoClub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) {
        // Splash only while the stored session is being restored (sub-second).
        if (session.isLoading) return const _Splash();
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.3)),
          // Sign-in and registration draw their own full-bleed backdrop and centre
          // their card, so they skip the phone frame on wide screens.
          child: ListenableBuilder(
            listenable: router.routerDelegate,
            builder: (_, __) {
              final path = router.routerDelegate.currentConfiguration.uri.path;
              return _PhoneFrame(fullBleed: path.startsWith('/auth'), desktop: path.startsWith('/merchant'), child: child ?? const SizedBox.shrink());
            },
          ),
        );
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            YanoLogo(height: 56),
            SizedBox(height: 28),
            SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.blue)),
          ],
        ),
      ),
    );
  }
}

/// On wide screens (desktop browser, tablet landscape) the app renders inside a
/// centred phone-sized frame so the layout is identical to the mobile app.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.child, this.fullBleed = false, this.desktop = false});
  final Widget child;
  final bool fullBleed;

  /// The merchant side: on a desktop-sized window it lays itself out across the full width
  /// (top bar and billing desk) instead of sitting in the phone frame.
  final bool desktop;

  static const double _maxWidth = 430;
  static const double _breakpoint = 640;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (fullBleed || c.maxWidth < _breakpoint) return child;
      if (desktop && c.maxWidth >= kDesktopBreakpoint) return child;
      final mq = MediaQuery.of(context);
      final height = c.maxHeight;
      return ColoredBox(
        color: const Color(0xFFE9EEF5),
        child: Stack(children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.blue.withValues(alpha: 0.10), const Color(0xFFE9EEF5), AppColors.mint.withValues(alpha: 0.12)],
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: _maxWidth,
              height: height,
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 40, offset: const Offset(0, 12))],
              ),
              clipBehavior: Clip.antiAlias,
              child: MediaQuery(
                data: mq.copyWith(size: Size(_maxWidth, height)),
                child: child,
              ),
            ),
          ),
        ]),
      );
    });
  }
}