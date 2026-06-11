// hatodhub/lib/screens/passenger/personal_info_pass.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hatodhub/utils/routes.dart';
import 'viewrating_qr.dart';
import 'home_pass.dart';
import 'rating_system.dart';
import 'ride_history_pass.dart';
import 'package:hatodhub/loginnew.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────

const _kYellow = Color(0xFFFEBA17);
const _kBlack = Color(0xFF272727);
const _kWhite = Color(0xFFFFFFFF);
const _kLightGrey = Color(0xFFF5F5F5);
const _kGreyText = Color(0xFF9E9E9E);
const _kDivider = Color(0xFFEEEEEE);
const _kRedLight = Color(0xFFFFEBEE);
const _kRed = Color(0xFFE53935);
const _kLightGray = Color(0xFFAAAAAA);

TextStyle _poppins({
  double size = 14,
  FontWeight weight = FontWeight.normal,
  Color color = _kBlack,
}) =>
    GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color);

TextStyle _inter({
  double size = 13,
  FontWeight weight = FontWeight.normal,
  Color color = _kBlack,
}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color);

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATED TAP WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class AnimatedTapWidget extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;

  const AnimatedTapWidget({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.95,
  });

  @override
  State<AnimatedTapWidget> createState() => _AnimatedTapWidgetState();
}

class _AnimatedTapWidgetState extends State<AnimatedTapWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
      reverseDuration: const Duration(milliseconds: 190),
    );
    _scale = Tween<double>(begin: 1.0, end: widget.scaleDown)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) {
        _ctrl.reverse();
        widget.onTap?.call();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PERSONAL INFO PASSENGER PAGE
// ─────────────────────────────────────────────────────────────────────────────

class PersonalInfoPassPage extends StatefulWidget {
  final String userName;

  const PersonalInfoPassPage({super.key, required this.userName});

  @override
  State<PersonalInfoPassPage> createState() => _PersonalInfoPassPageState();
}

class _PersonalInfoPassPageState extends State<PersonalInfoPassPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 4; // Profile tab is active

  String _fullName = '';
  String _email = '';
  String _phone = '';

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final doc =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();

    if (!doc.exists || !mounted) return;

    final data = doc.data()!;
    setState(() {
      _fullName = data['fullName'] as String? ?? widget.userName;
      _email = data['email'] as String? ?? '';
      _phone = data['phone'] as String? ?? '';
    });
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kLightGrey,
      bottomNavigationBar: _buildBottomNavBar(context),
      body: SafeArea(
        bottom: false,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Column(
              children: [
                _topBar(context),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _profileCard(),
                        const SizedBox(height: 20),
                        _sectionTitle("Personal Information"),
                        const SizedBox(height: 10),
                        _personalInfoCard(),
                        const SizedBox(height: 20),
                        _sectionTitle("Preferred Payment"),
                        const SizedBox(height: 10),
                        _paymentCard(),
                        const SizedBox(height: 20),
                        _sectionTitle("Support"),
                        const SizedBox(height: 10),
                        _supportCard(),
                        const SizedBox(height: 10),
                        _signOutCard(),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── TOP BAR — avatar removed ───────────────────────────────────────────────

  Widget _topBar(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          AnimatedTapWidget(
            onTap: () => Navigator.maybePop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _kLightGrey,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: _kBlack),
            ),
          ),
          const SizedBox(width: 12),
          Text("My Profile",
              style: _poppins(size: 18, weight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ── PROFILE CARD ──────────────────────────────────────────────────────────

  Widget _profileCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: _kYellow, width: 2.5),
              color: _kLightGrey,
              boxShadow: [
                BoxShadow(
                  color: _kYellow.withOpacity(0.2),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/user_avatar.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.person, size: 40),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _fullName.isEmpty ? widget.userName : _fullName,
            style: _poppins(size: 20, weight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            decoration: BoxDecoration(
              color: _kYellow,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: _kYellow.withOpacity(0.4),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Text("Pro User",
                style:
                    _inter(size: 12, weight: FontWeight.w600, color: _kWhite)),
          ),
        ],
      ),
    );
  }

  // ── SECTION TITLE ─────────────────────────────────────────────────────────

  Widget _sectionTitle(String text) {
    return Text(text, style: _poppins(size: 15, weight: FontWeight.bold));
  }

  // ── PERSONAL INFO CARD ────────────────────────────────────────────────────

  Widget _personalInfoCard() {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _infoRow(
            icon: Icons.mail_outline_rounded,
            label: "Email Address",
            value: _email.isEmpty ? '—' : _email,
            showDivider: true,
          ),
          _infoRow(
            icon: Icons.phone_outlined,
            label: "Phone Number",
            value: _phone.isEmpty ? '—' : _phone,
            showDivider: false,
          ),
        ],
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
    required bool showDivider,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: _kGreyText),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: _inter(
                          size: 11,
                          weight: FontWeight.w500,
                          color: _kGreyText)),
                  const SizedBox(height: 2),
                  Text(value,
                      style: _inter(
                          size: 13, weight: FontWeight.w400, color: _kBlack)),
                ],
              ),
            ],
          ),
        ),
        if (showDivider)
          Divider(
              height: 1,
              thickness: 1,
              color: _kDivider,
              indent: 16,
              endIndent: 16),
      ],
    );
  }

  // ── PAYMENT CARD ──────────────────────────────────────────────────────────

  Widget _paymentCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _kLightGrey,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.account_balance_wallet_outlined,
                size: 20, color: _kGreyText),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Cash", style: _poppins(size: 14, weight: FontWeight.w600)),
              Text("Default payment method",
                  style: _inter(size: 12, color: _kGreyText)),
            ],
          ),
          const Spacer(),
          AnimatedTapWidget(
            onTap: () => HapticFeedback.lightImpact(),
            child: Text("Edit",
                style:
                    _inter(size: 13, weight: FontWeight.w600, color: _kYellow)),
          ),
        ],
      ),
    );
  }

  // ── SUPPORT CARD ──────────────────────────────────────────────────────────

  Widget _supportCard() {
    return Container(
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _supportRow(
            icon: Icons.help_outline_rounded,
            label: "Help Center",
            showDivider: true,
          ),
          _supportRow(
            icon: Icons.shield_outlined,
            label: "Safety Guidelines",
            showDivider: false,
          ),
        ],
      ),
    );
  }

  Widget _supportRow({
    required IconData icon,
    required String label,
    required bool showDivider,
  }) {
    return AnimatedTapWidget(
      onTap: () => HapticFeedback.selectionClick(),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Icon(icon, size: 22, color: _kBlack),
                const SizedBox(width: 14),
                Text(label,
                    style: _inter(
                        size: 14, weight: FontWeight.w500, color: _kBlack)),
                const Spacer(),
                const Icon(Icons.chevron_right_rounded,
                    size: 20, color: _kGreyText),
              ],
            ),
          ),
          if (showDivider)
            Divider(
                height: 1,
                thickness: 1,
                color: _kDivider,
                indent: 16,
                endIndent: 16),
        ],
      ),
    );
  }

  // ── SIGN OUT CARD ─────────────────────────────────────────────────────────

  Widget _signOutCard() {
    return AnimatedTapWidget(
      onTap: () async {
        HapticFeedback.mediumImpact();

        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text('Sign Out',
                style: _poppins(size: 16, weight: FontWeight.bold)),
            content: Text('Are you sure you want to sign out?',
                style: _inter(size: 13, color: _kGreyText)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Cancel',
                    style: _inter(
                        size: 13, weight: FontWeight.w600, color: _kGreyText)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Sign Out',
                    style: _inter(
                        size: 13, weight: FontWeight.w600, color: _kRed)),
              ),
            ],
          ),
        );

        if (confirm != true) return;

        await FirebaseAuth.instance.signOut();
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginNewPage()),
          (route) => false,
        );
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: _kRedLight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(Icons.logout_rounded, size: 22, color: _kRed),
            const SizedBox(width: 14),
            Text("Sign Out",
                style: _inter(size: 14, weight: FontWeight.w600, color: _kRed)),
          ],
        ),
      ),
    );
  }

  // ── BOTTOM NAV BAR ────────────────────────────────────────────────────────

  Widget _buildBottomNavBar(BuildContext context) {
    final items = [
      _NavItem(
          icon: Icons.home_outlined,
          activeIcon: Icons.home_rounded,
          label: "Home"),
      _NavItem(
          icon: Icons.star_outline_rounded,
          activeIcon: Icons.star_rounded,
          label: "Ratings"),
      _NavItem(
          icon: Icons.qr_code_scanner_rounded,
          activeIcon: Icons.qr_code_scanner_rounded,
          label: "Scan QR",
          isScan: true),
      _NavItem(
          icon: Icons.history_outlined,
          activeIcon: Icons.history_rounded,
          label: "History"),
      _NavItem(
          icon: Icons.person_outline_rounded,
          activeIcon: Icons.person_rounded,
          label: "Profile"),
    ];

    final bottomPad = MediaQuery.of(context).padding.bottom;

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: _kWhite,
          boxShadow: [
            BoxShadow(
              color: _kBlack.withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(8, 10, 8, bottomPad > 0 ? bottomPad : 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(items.length, (i) {
            final item = items[i];
            final isActive = _activeNav == i;

            // ── Scan QR (center) ─────────────────────────────────────────
            if (item.isScan) {
              return _AnimatedNavTap(
                onTap: () {
                  setState(() => _activeNav = i);
                  Navigator.push(
                    context,
                    smoothRoute(ViewRatingQrPage(userName: widget.userName)),
                  );
                },
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: _kYellow,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: _kYellow.withOpacity(0.45),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.qr_code_scanner_rounded,
                      color: _kWhite, size: 26),
                ),
              );
            }

            return _AnimatedNavTap(
              onTap: () {
                if (_activeNav == i) return;
                setState(() => _activeNav = i);

                if (i == 0) {
                  // Home
                  Navigator.pushReplacement(
                    context,
                    navRoute(HomePassPage(userName: widget.userName)),
                  );
                } else if (i == 1) {
                  // Ratings
                  Navigator.push(
                    context,
                    smoothRoute(RatingSystemPage(userName: widget.userName)),
                  );
                } else if (i == 3) {
                  // History
                  Navigator.push(
                    context,
                    smoothRoute(RideHistoryPassPage(userName: widget.userName)),
                  );
                }
                // i == 4 → Profile (current page, do nothing)
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isActive ? item.activeIcon : item.icon,
                    size: 24,
                    color: isActive ? _kYellow : _kLightGray,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    style: isActive
                        ? _inter(
                            size: 10,
                            weight: FontWeight.w600,
                            color: _kYellow,
                          )
                        : _inter(
                            size: 10,
                            weight: FontWeight.w500,
                            color: _kLightGray,
                          ),
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPERS
// ─────────────────────────────────────────────────────────────────────────────

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isScan;

  _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.isScan = false,
  });
}

class _AnimatedNavTap extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _AnimatedNavTap({required this.child, required this.onTap});

  @override
  State<_AnimatedNavTap> createState() => _AnimatedNavTapState();
}

class _AnimatedNavTapState extends State<_AnimatedNavTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 190),
  );
  late final Animation<double> _scale = Tween<double>(begin: 1.0, end: 0.88)
      .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) {
        _ctrl.reverse();
        widget.onTap();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}
