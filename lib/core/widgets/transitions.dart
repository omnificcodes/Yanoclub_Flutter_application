import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'desktop.dart';

/// The one route transition used for detail screens: a short fade with a
/// slight rise (240 ms, easeOutCubic). Shell tabs switch instantly, full-screen
/// flows keep Material's dialog transition. When the OS asks for reduced
/// motion the page simply appears.
///
/// Usage in GoRouter: `pageBuilder: (c, s) => appPage(s, const Screen())`.
CustomTransitionPage<T> appPage<T>(GoRouterState state, Widget child) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    // Phone-designed pages open as a centred panel on the merchant desktop layout.
    child: DesktopCentered(child: child),
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.of(context).disableAnimations) return child;
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}
