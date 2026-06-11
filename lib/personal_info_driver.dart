// hatodhub/lib/screens/driver/personal_info_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// UPDATED: Added "Show QR" button on the profile card.
//          Tapping it opens a bottom sheet displaying the driver's QR code
//          (contains their Firestore UID) for passengers to scan and rate.
//
// pubspec.yaml — add:
//   qr_flutter: ^4.1.0
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_driver.dart';
import 'earnings_driver.dart';
import 'ride_history_driver.dart';
import 'package:hatodhub/loginnew.dart' show LoginNewPage;
import 'drivers_rating.dart';
import 'package:gal/gal.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'dart:typed_data';

// ─── Document model ────────────────────────────────────────────────────────
class _Document {
  final String title;
  final String expiry;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final bool isVerified;

  const _Document({
    required this.title,
    required this.expiry,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
  });
}

// ─── Page ──────────────────────────────────────────────────────────────────

class PersonalInfoDriverPage extends StatefulWidget {
  final String userName;

  const PersonalInfoDriverPage({super.key, required this.userName});

  @override
  State<PersonalInfoDriverPage> createState() => _PersonalInfoDriverPageState();
}

class _PersonalInfoDriverPageState extends State<PersonalInfoDriverPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 4;

  String _fullName = '';
  String? _driverUid; // ── NEW: used to generate QR

  late final AnimationController _fadeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final Animation<double> _fadeAnim =
      CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
  late final Animation<Offset> _slideAnim =
      Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
          .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));

  static const _documents = [
    _Document(
      title: "Driver's License",
      expiry: 'Expires Oct. 23, 2035',
      icon: Icons.badge_outlined,
      iconBg: Color(0xFFEFF6FF),
      iconColor: kBlue,
    ),
    _Document(
      title: 'Vehicle Registration',
      expiry: 'Expires Feb. 12, 2028',
      icon: Icons.insert_drive_file_outlined,
      iconBg: Color(0xFFF5F0FF),
      iconColor: Color(0xFF9B59B6),
    ),
    _Document(
      title: 'Certificate',
      expiry: 'Expires Apr. 9, 2027',
      icon: Icons.verified_outlined,
      iconBg: Color(0xFFFFF0F0),
      iconColor: Color(0xFFE05555),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _fadeCtrl.forward();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    if (!doc.exists || !mounted) return;
    setState(() {
      _fullName = doc.data()!['fullName'] as String? ?? widget.userName;
      _driverUid = uid; // ── NEW: store UID for QR
    });
  }

  Future<void> _handleSignOut() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Sign Out',
            style: kPoppins(size: 16, weight: FontWeight.w700)),
        content: Text('Are you sure you want to sign out?',
            style: kInter(size: 13, color: kGrey)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel',
                style: kInter(size: 13, weight: FontWeight.w600, color: kGrey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Sign Out',
                style: kInter(
                    size: 13,
                    weight: FontWeight.w600,
                    color: const Color(0xFFE53935))),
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
  }

  // ── NEW: show QR bottom sheet ──────────────────────────────────────────
  void _showQrBottomSheet() {
    if (_driverUid == null) return;
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _QrBottomSheet(
        driverUid: _driverUid!,
        driverName: _fullName.isEmpty ? widget.userName : _fullName,
      ),
    );
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _handleNavTap(int i) {
    if (i == _activeNav) return;
    switch (i) {
      case 0:
        Navigator.pushReplacement(
            context, navRoute(HomeDriverPage(userName: widget.userName)));
        break;
      case 1:
        Navigator.pushReplacement(
            context, navRoute(EarningsDriverPage(userName: widget.userName)));
        break;
      case 2:
        Navigator.pushReplacement(
            context, navRoute(DriversRatingPage(userName: widget.userName)));
        break;
      case 3:
        Navigator.pushReplacement(context,
            navRoute(RideHistoryDriverPage(userName: widget.userName)));
        break;
      case 4:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLightGrey,
      body: SafeArea(
        bottom: false,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Column(
              children: [
                _TopBar(
                  onBack: () => Navigator.maybePop(context),
                  onSignOut: _handleSignOut,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(kHPad, 18, kHPad, 8),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── CHANGED: pass onShowQr to profile card ────────
                        _ProfileCard(
                          userName:
                              _fullName.isEmpty ? widget.userName : _fullName,
                          onShowQr:
                              _driverUid != null ? _showQrBottomSheet : null,
                        ),
                        const SizedBox(height: 22),
                        _VehicleSection(),
                        const SizedBox(height: 22),
                        Text('Documents',
                            style: kPoppins(size: 16, weight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        ...List.generate(
                            _documents.length,
                            (i) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _DocumentCard(
                                      doc: _documents[i], index: i),
                                )),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                HatodHubNavBar(
                  selectedIndex: _activeNav,
                  onTap: _handleNavTap,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Top Bar ───────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onSignOut;

  const _TopBar({required this.onBack, required this.onSignOut});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kLightGrey,
      padding: const EdgeInsets.symmetric(horizontal: kHPad, vertical: 14),
      child: Row(
        children: [
          TapScale(
            onTap: onBack,
            child:
                const Icon(Icons.arrow_back_rounded, size: 22, color: kBlack),
          ),
          const SizedBox(width: 12),
          Text('Personal Information',
              style: kPoppins(size: 18, weight: FontWeight.w700)),
          const Spacer(),
          TapScale(
            onTap: onSignOut,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: kYellow.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.logout_rounded, size: 18, color: kYellow),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Profile Card ──────────────────────────────────────────────────────────

class _ProfileCard extends StatelessWidget {
  final String userName;
  final VoidCallback? onShowQr; // ── NEW

  const _ProfileCard({required this.userName, this.onShowQr}); // ── NEW

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: kCardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: kYellow, width: 2.5),
                      color: kLightGrey,
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/user_avatar.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.person_rounded,
                          size: 34,
                          color: kGrey,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -4,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: kYellow,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: kYellow.withOpacity(0.4),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                size: 10, color: kWhite),
                            const SizedBox(width: 2),
                            Text('4.5',
                                style: kInter(
                                    size: 9,
                                    weight: FontWeight.w700,
                                    color: kWhite)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(userName,
                        style: kPoppins(size: 16, weight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text('Verified Pro Driver',
                        style: kInter(size: 12, color: kGrey)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: kYellow.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: kYellow.withOpacity(0.4), width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified_rounded,
                              size: 12, color: kYellow),
                          const SizedBox(width: 4),
                          Text('Profile Verified',
                              style: kInter(
                                  size: 10.5,
                                  weight: FontWeight.w600,
                                  color: kYellow)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // ── NEW: Show My QR button ─────────────────────────────────────
          const SizedBox(height: 14),
          Divider(height: 1, color: kBorder),
          const SizedBox(height: 14),
          TapScale(
            onTap: onShowQr ?? () {},
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: kYellow,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: kYellow.withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.qr_code_rounded, size: 18, color: kWhite),
                  const SizedBox(width: 8),
                  Text(
                    'Show My QR Code',
                    style: kPoppins(
                        size: 13, weight: FontWeight.w700, color: kWhite),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── QR Bottom Sheet ───────────────────────────────────────────────────────
// ── NEW: entirely new widget ───────────────────────────────────────────────

class _QrBottomSheet extends StatefulWidget {
  final String driverUid;
  final String driverName;

  const _QrBottomSheet({
    required this.driverUid,
    required this.driverName,
  });

  @override
  State<_QrBottomSheet> createState() => _QrBottomSheetState();
}

class _QrBottomSheetState extends State<_QrBottomSheet> {
  final GlobalKey _qrKey = GlobalKey();
  bool _isSaving = false;

  Future<void> _saveQrToGallery() async {
    setState(() => _isSaving = true);
    try {
      final hasAccess = await Gal.hasAccess(toAlbum: true);
      if (!hasAccess) await Gal.requestAccess(toAlbum: true);

      final boundary =
          _qrKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final imageBytes = byteData!.buffer.asUint8List();

      await Gal.putImageBytes(imageBytes, album: 'HatodHub');

      if (mounted) _showSnack('QR Code saved to gallery!');
    } catch (e) {
      debugPrint('QR SAVE ERROR: $e'); // <-- add this
      if (mounted) _showSnack('Could not save QR code.', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_rounded,
              color: kWhite,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(message, style: kInter(size: 13, color: kWhite)),
          ],
        ),
        backgroundColor: isError ? const Color(0xFFE53935) : kGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Drag handle ──────────────────────────────────────────────
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: kBorder,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 20),

          // ── Title ────────────────────────────────────────────────────
          Text(
            'My QR Code',
            style: kPoppins(size: 18, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Let passengers scan this to rate you.',
            style: kInter(size: 13, color: kGrey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),

          // ── QR code card (wrapped in Screenshot) ─────────────────────
          RepaintBoundary(
            key: _qrKey,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kWhite,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: kYellow, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: kYellow.withOpacity(0.18),
                    blurRadius: 24,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // QR image
                  QrImageView(
                    data: widget.driverUid,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: kWhite,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: kBlack,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: kBlack,
                    ),
                  ),

                  const SizedBox(height: 14),
                  Divider(height: 1, color: kBorder),
                  const SizedBox(height: 14),

                  // Driver name under QR
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: kLightGrey,
                          border: Border.all(color: kYellow, width: 1.5),
                        ),
                        child: const Icon(Icons.person_rounded,
                            size: 16, color: kGrey),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        widget.driverName,
                        style: kPoppins(size: 14, weight: FontWeight.w700),
                      ),
                    ],
                  ),

                  // ── Branded footer inside screenshot ─────────────────
                  const SizedBox(height: 12),
                  Text(
                    'HatodHub Driver QR',
                    style: kInter(
                      size: 10,
                      color: kGrey,
                      weight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // ── Info label ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kYellow.withOpacity(0.3), width: 1),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: kYellow),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Show this QR code to your passenger after the ride.',
                    style: kInter(size: 12, color: kBlack.withOpacity(0.6)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Save to Gallery button ────────────────────────────────────
          TapScale(
            onTap: _isSaving
                ? () {}
                : () {
                    _saveQrToGallery();
                  },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: kYellow,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: kYellow.withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(kWhite),
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.download_rounded,
                              size: 18, color: kWhite),
                          const SizedBox(width: 8),
                          Text(
                            'Save to Gallery',
                            style: kPoppins(
                                size: 13,
                                weight: FontWeight.w700,
                                color: kWhite),
                          ),
                        ],
                      ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // ── Close button ─────────────────────────────────────────────
          TapScale(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: kBlack,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(
                  'Close',
                  style: kPoppins(
                      size: 14, weight: FontWeight.w700, color: kWhite),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Vehicle Section ───────────────────────────────────────────────────────

class _VehicleSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Vehicle Information',
                style: kPoppins(size: 16, weight: FontWeight.w700)),
            TapScale(
              onTap: () {},
              child: Text('Edit',
                  style: kInter(
                      size: 13, weight: FontWeight.w600, color: kYellow)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: kCardDecoration(),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: kLightGrey,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.electric_rickshaw_rounded,
                        size: 28,
                        color: kGrey,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ABCD 1234',
                              style:
                                  kPoppins(size: 18, weight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('Pedicab • Standard',
                              style: kInter(size: 12, color: kGrey)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: kBlue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text('Verified',
                          style: kInter(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: kBlue)),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: kBorder),
              IntrinsicHeight(
                child: Row(
                  children: [
                    _VehicleStat(label: 'CONDITION', value: 'Excellent'),
                    VerticalDivider(width: 1, color: kBorder),
                    _VehicleStat(label: 'CAPACITY', value: '6 pax'),
                    VerticalDivider(width: 1, color: kBorder),
                    _VehicleStat(label: 'YEAR', value: '2023'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VehicleStat extends StatelessWidget {
  final String label;
  final String value;
  const _VehicleStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(label,
                style: kInter(
                    size: 9.5,
                    weight: FontWeight.w600,
                    color: kBlack.withOpacity(0.4))),
            const SizedBox(height: 4),
            Text(value, style: kPoppins(size: 13, weight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

// ─── Document Card ─────────────────────────────────────────────────────────

class _DocumentCard extends StatefulWidget {
  final _Document doc;
  final int index;
  const _DocumentCard({required this.doc, required this.index});

  @override
  State<_DocumentCard> createState() => _DocumentCardState();
}

class _DocumentCardState extends State<_DocumentCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, 0.1), end: Offset.zero)
          .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 80 * widget.index), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: TapScale(
          onTap: () {},
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: kCardDecoration(),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: widget.doc.iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(widget.doc.icon,
                      size: 22, color: widget.doc.iconColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.doc.title,
                          style: kPoppins(size: 13.5, weight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(widget.doc.expiry,
                          style: kInter(size: 11, color: kGrey)),
                    ],
                  ),
                ),
                if (widget.doc.isVerified)
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: kGreen.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_rounded,
                        size: 16, color: kGreen),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
