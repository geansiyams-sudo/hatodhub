// hatodhub/lib/utils/app_theme.dart
// ─────────────────────────────────────────────────────────────────────────────
// Shared design tokens, text styles, and reusable widgets for HatodHub.
// Import this file instead of re-declaring tokens in every screen.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ─── Brand Colors ─────────────────────────────────────────────────────────────
const kYellow    = Color(0xFFFEBA17);
const kBlack     = Color(0xFF272727);
const kWhite     = Color(0xFFFFFFFF);
const kGrey      = Color(0xFF9E9E9E);
const kLightGrey = Color(0xFFF5F5F5);
const kBorder    = Color(0xFFEEEEEE);
const kGreen     = Color(0xFF22C55E);
const kRed       = Color(0xFFEF4444);
const kBlue      = Color(0xFF3B82F6);
const kOrange    = Color(0xFFF97316);
const kCardBg    = Color(0xFFF2F2F2);
const kDarkCard  = Color(0xFF2E2E2E);

// ─── Typography Helpers ───────────────────────────────────────────────────────
/// Poppins – headings, large numbers, bold UI labels
TextStyle kPoppins({
  double size = 14,
  FontWeight weight = FontWeight.normal,
  Color color = kBlack,
}) =>
    GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color);

/// Inter – body copy, captions, smaller UI elements
TextStyle kInter({
  double size = 13,
  FontWeight weight = FontWeight.normal,
  Color color = kBlack,
}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color);

// ─── Shared Spacing Constants ─────────────────────────────────────────────────
const kHPad    = 16.0;  // horizontal page padding
const kVPad    = 16.0;  // vertical section padding
const kRadius  = 14.0;  // default card border radius
const kRadiusL = 18.0;  // large card border radius

// ─── Shared Card Decoration ───────────────────────────────────────────────────
BoxDecoration kCardDecoration({
  Color color = kWhite,
  double radius = kRadius,
  Color borderColor = kBorder,
  double borderWidth = 1.0,
  List<BoxShadow>? shadows,
}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: shadows ??
          [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
    );

// ─────────────────────────────────────────────────────────────────────────────
// TapScale — universal press-to-scale animation widget
// Usage: TapScale(onTap: ..., child: ...)
// ─────────────────────────────────────────────────────────────────────────────
class TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double scaleFactor;

  const TapScale({
    super.key,
    required this.child,
    required this.onTap,
    this.scaleFactor = 0.93,
  });

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
    reverseDuration: const Duration(milliseconds: 180),
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: widget.scaleFactor,
  ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => _ctrl.forward(),
        onTapUp: (_) {
          _ctrl.reverse();
          widget.onTap();
        },
        onTapCancel: () => _ctrl.reverse(),
        child: ScaleTransition(scale: _scale, child: widget.child),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// HatodHubNavBar — unified bottom navigation bar used across all screens.
//
// Navigation mapping:
//   0 → Dashboard  (HomeDriverPage)
//   1 → Earnings   (EarningsDriverPage)
//   2 → Ratings    (placeholder)
//   3 → History    (RideHistoryDriverPage)
//   4 → Profile    (PersonalInfoDriverPage)
// ─────────────────────────────────────────────────────────────────────────────
class HatodHubNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  static const _items = [
    _NavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Dashboard',
    ),
    _NavItem(
      icon: Icons.monetization_on_outlined,
      activeIcon: Icons.monetization_on_rounded,
      label: 'Earnings',
    ),
    _NavItem(
      icon: Icons.star_outline_rounded,
      activeIcon: Icons.star_rounded,
      label: 'Ratings',
    ),
    _NavItem(
      icon: Icons.history_rounded,
      activeIcon: Icons.history_rounded,
      label: 'History',
    ),
    _NavItem(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: 'Profile',
    ),
  ];

  const HatodHubNavBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        border: Border(top: BorderSide(color: kBorder, width: 1)),
        boxShadow: [
          BoxShadow(
            color: kBlack.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(8, 10, 8, 10 + bottomPad),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_items.length, (i) {
          final item = _items[i];
          final isActive = selectedIndex == i;
          return TapScale(
            onTap: () => onTap(i),
            child: SizedBox(
              width: 60,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      isActive ? item.activeIcon : item.icon,
                      key: ValueKey(isActive),
                      size: 22,
                      color: isActive ? kYellow : kGrey,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    textAlign: TextAlign.center,
                    style: kInter(
                      size: 9.5,
                      weight: isActive ? FontWeight.w600 : FontWeight.w500,
                      color: isActive ? kYellow : kGrey,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}
