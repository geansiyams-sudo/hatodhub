// hatodhub/lib/utils/routes.dart
// ─────────────────────────────────────────────────────────────────────────────
// Route helpers for HatodHub.
//   • smoothRoute  — fade + slight slide, used for most push transitions.
//   • navRoute     — used by HatodHubNavBar when switching primary tabs
//                    (no back stack buildup; uses pushReplacement semantics).
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';

/// Standard smooth transition: fade + 5% slide from bottom-right.
/// Duration: 250 ms  |  Curve: easeOut
Route smoothRoute(Widget page) {
  return PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 250),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      const begin = Offset(0.05, 0.05);
      const end   = Offset.zero;

      final tween = Tween(begin: begin, end: end)
          .chain(CurveTween(curve: Curves.easeOut));

      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: animation.drive(tween),
          child: child,
        ),
      );
    },
  );
}

/// Tab-switch route: pure fade, slightly faster.
/// Use with Navigator.pushReplacement to avoid stacking primary screens.
Route navRoute(Widget page) {
  return PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}
