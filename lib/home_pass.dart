// hatodhub/lib/screens/passenger/home_pass.dart
// ─────────────────────────────────────────────────────────────────────────────
// UPDATED:
//   • Notification listener now uses Firebase UID (not display name)
//   • Auto-popup dialog when driver accepts the ride
//   • Auto-popup CONFIRM dialog when driver completes the ride
//     → tapping "Confirm" writes completedAt to the booking document
//   • Notification bell shows LIVE unread badge from Firestore
//   • Tapping the bell opens a bottom sheet
//   • "Mark all read" button inside the sheet clears the badge
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'bookride_pass.dart';
import 'check_driver_pass.dart';
import 'viewrating_qr.dart';
import 'personal_info_pass.dart';
import 'calc_fare.dart';
import 'package:hatodhub/utils/routes.dart';
import 'rating_system.dart';
import 'ride_history_pass.dart';

// ─── Brand tokens ────────────────────────────────────────────────────────────
const kYellow = Color(0xFFFEBA17);
const kBlack = Color(0xFF272727);
const kWhite = Color(0xFFFFFFFF);
const kLightGray = Color(0xFFAAAAAA);
const kBorder = Color(0xFFE3E3E3);
const kDarkCard = Color(0xFF2E2E2E);
const kDarkInner = Color(0xFF3A3A3A);
const kBlueCircle = Color(0xFF3B82F6);
const kLightGrey = Color(0xFFF5F5F5);
const kGreyText = Color(0xFF9E9E9E);
const kDivider = Color(0xFFEEEEEE);

// ─── Text helpers ─────────────────────────────────────────────────────────────
TextStyle poppins({
  double size = 14,
  FontWeight weight = FontWeight.normal,
  Color color = kBlack,
}) =>
    GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color);

TextStyle inter({
  double size = 13,
  FontWeight weight = FontWeight.normal,
  Color color = kBlack,
}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color);

// ─── Shared AnimatedTapWidget ─────────────────────────────────────────────────
class AnimatedTapWidget extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;

  const AnimatedTapWidget({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.93,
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

// ═══════════════════════════════════════════════════════════════════════════════
// HOME PASS PAGE
// ═══════════════════════════════════════════════════════════════════════════════

class HomePassPage extends StatefulWidget {
  final String userName;
  const HomePassPage({super.key, required this.userName});

  @override
  State<HomePassPage> createState() => _HomePassPageState();
}

class _HomePassPageState extends State<HomePassPage>
    with SingleTickerProviderStateMixin {
  int _selectedNav = 0;
  bool _locationAvailable = true;

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  int pedicabCount = 0;
  StreamSubscription? _driverCountSub;
  Position? _myPosition;

  // ── live unread notification count ──────────────────────────────────────
  int _unreadCount = 0;
  StreamSubscription? _notifSub;

  // ── current Firebase UID (used for Firestore queries) ───────────────────
  String? _currentUid;

  final String fareFirst = '₱17.00';
  final String fareSucceeding = '₱5.00';

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
    _initNearbyDrivers();
    _initNotificationListener();
  }

  // ── subscribe to unread notifications using real Firebase UID ──────────
  void _initNotificationListener() {
    // Use the real UID, not the display name passed as userName
    _currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (_currentUid == null) return;

    _notifSub = FirebaseFirestore.instance
        .collection('notifications')
        .where('userId', isEqualTo: _currentUid)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;

      setState(() => _unreadCount = snap.docs.length);

      for (final doc in snap.docs) {
        final data = doc.data() as Map<String, dynamic>;

        // ── Auto-popup: ride_accepted ──────────────────────────────────
        if (data['type'] == 'ride_accepted' && data['popupShown'] != true) {
          doc.reference.update({'popupShown': true});

          _showRideAcceptedDialog(
            driverName: data['driverName'] as String? ?? 'Your driver',
            driverPhone: data['driverPhone'] as String? ?? '',
            bookingId: data['bookingId'] as String? ?? '',
          );
          break; // only one popup at a time
        }

        // ── Auto-popup: ride_completed ─────────────────────────────────
        if (data['type'] == 'ride_completed' && data['popupShown'] != true) {
          doc.reference.update({'popupShown': true});

          _showRideCompletedDialog(
            driverName: data['driverName'] as String? ?? 'Your driver',
            bookingId: data['bookingId'] as String? ?? '',
            notifRef: doc.reference,
          );
          break; // only one popup at a time
        }
      }
    });
  }

  // ── Show ride accepted popup dialog ────────────────────────────────────
  void _showRideAcceptedDialog({
    required String driverName,
    required String driverPhone,
    required String bookingId,
  }) {
    Future.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => Dialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          elevation: 0,
          backgroundColor: kWhite,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Animated icon circle ──────────────────────────────────
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: kYellow.withOpacity(0.12),
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: kYellow.withOpacity(0.35), width: 2),
                  ),
                  child: const Icon(
                    Icons.electric_rickshaw_rounded,
                    color: kYellow,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 18),

                // ── Title ─────────────────────────────────────────────────
                Text(
                  'Driver Accepted! 🎉',
                  style: poppins(size: 18, weight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),

                // ── Subtitle ──────────────────────────────────────────────
                Text(
                  '$driverName is on the way to pick you up.',
                  style: inter(size: 13, color: kLightGray),
                  textAlign: TextAlign.center,
                ),

                // ── Driver phone ──────────────────────────────────────────
                if (driverPhone.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: kLightGrey,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.phone_rounded,
                            size: 16, color: kYellow),
                        const SizedBox(width: 8),
                        Text(
                          driverPhone,
                          style: poppins(
                              size: 14, weight: FontWeight.w600, color: kBlack),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 22),

                // ── Got it button ─────────────────────────────────────────
                AnimatedTapWidget(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: kYellow,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: kYellow.withOpacity(0.4),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        'Got it!',
                        style: inter(
                            size: 14, weight: FontWeight.bold, color: kBlack),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  // ── ADDED: Show ride completed confirm dialog ───────────────────────────
  void _showRideCompletedDialog({
    required String driverName,
    required String bookingId,
    required DocumentReference notifRef,
  }) {
    Future.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => _RideCompletedDialog(
          driverName: driverName,
          bookingId: bookingId,
          notifRef: notifRef,
        ),
      );
    });
  }

  // ── mark all notifications as read ─────────────────────────────────────
  Future<void> _markAllNotificationsRead() async {
    if (_currentUid == null) return;
    final batch = FirebaseFirestore.instance.batch();
    final unread = await FirebaseFirestore.instance
        .collection('notifications')
        .where('userId', isEqualTo: _currentUid)
        .where('isRead', isEqualTo: false)
        .get();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  // ── open notifications bottom sheet ────────────────────────────────────
  void _openNotificationsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PassNotificationsSheet(
        userId: _currentUid ?? '',
        unreadCount: _unreadCount,
        onMarkAllRead: _markAllNotificationsRead,
      ),
    );
  }

  Future<void> _initNearbyDrivers() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _listenAllOnlineDrivers();
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _listenAllOnlineDrivers();
        return;
      }

      _myPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          _listenAllOnlineDrivers();
          throw Exception('Location timeout');
        },
      );

      Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 20,
        ),
      ).listen((pos) {
        if (mounted) setState(() => _myPosition = pos);
      });

      _listenDriversWithDistance();
    } catch (e) {
      debugPrint('Location error: $e');
      _listenAllOnlineDrivers();
    }
  }

  void _listenDriversWithDistance() {
    _driverCountSub = FirebaseFirestore.instance
        .collection('users')
        .where('accountType', isEqualTo: 'Driver')
        .where('isOnline', isEqualTo: true)
        .snapshots()
        .listen((snapshot) {
      if (_myPosition == null) return;

      int count = 0;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final lat = data['latitude'];
        final lng = data['longitude'];
        if (lat == null || lng == null) continue;

        final double distanceInMeters = Geolocator.distanceBetween(
          _myPosition!.latitude,
          _myPosition!.longitude,
          lat as double,
          lng as double,
        );

        if (distanceInMeters <= 2000) count++;
      }

      if (mounted) setState(() => pedicabCount = count);
    });
  }

  void _listenAllOnlineDrivers() {
    setState(() => _locationAvailable = false);
    _driverCountSub = FirebaseFirestore.instance
        .collection('users')
        .where('accountType', isEqualTo: 'Driver')
        .where('isOnline', isEqualTo: true)
        .snapshots()
        .listen((snapshot) {
      if (mounted) setState(() => pedicabCount = snapshot.docs.length);
    });
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _driverCountSub?.cancel();
    _notifSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: kLightGrey,

      // ── Floating Chat/Message Button ──────────────────────────────────────
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 50),
        child: AnimatedTapWidget(
          onTap: () {
            // TODO: open messages / chat
          },
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: kYellow,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: kYellow.withOpacity(0.45),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.chat_bubble_rounded,
              color: kWhite,
              size: 24,
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,

      // ── Bottom Navbar ─────────────────────────────────────────────────────
      bottomNavigationBar: _PassBottomNavBar(
        selectedIndex: _selectedNav,
        onTap: (i) {
          if (i == _selectedNav) return;
          setState(() => _selectedNav = i);
          if (i == 1) {
            Navigator.push(
              context,
              smoothRoute(RatingSystemPage(userName: widget.userName)),
            );
          } else if (i == 2) {
            Navigator.push(context, smoothRoute(const ViewRatingQrPage()));
          } else if (i == 3) {
            Navigator.push(context,
                smoothRoute(RideHistoryPassPage(userName: widget.userName)));
          } else if (i == 4) {
            Navigator.push(context,
                smoothRoute(PersonalInfoPassPage(userName: widget.userName)));
          }
        },
      ),

      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: Column(
            children: [
              // ── Top Navbar ──────────────────────────────────────────────
              _TopNavBar(
                unreadCount: _unreadCount,
                userName: widget.userName,
                onNotificationTap: _openNotificationsSheet,
              ),

              // ── Scrollable body ─────────────────────────────────────────
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Greeting
                      Text(
                        'Hi! ${widget.userName} 👋',
                        style: poppins(
                            size: 26, weight: FontWeight.w800, color: kBlack),
                      ),
                      const SizedBox(height: 3),
                      Text('Ready for your next ride?',
                          style: inter(size: 13, color: kLightGray)),

                      const SizedBox(height: 18),

                      // Map card
                      _MapCard(
                        pedicabCount: pedicabCount,
                        locationAvailable: _locationAvailable,
                        myPosition: _myPosition,
                      ),

                      const SizedBox(height: 14),

                      // Two side-by-side quick cards
                      Row(
                        children: [
                          Expanded(
                            child: AnimatedTapWidget(
                              onTap: () {
                                // TODO: Toda Association
                              },
                              child: const _QuickCard(
                                circleColor: kYellow,
                                icon: Icons.store_rounded,
                                title: 'Toda Association',
                                subtitle: 'Verified local terminal',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AnimatedTapWidget(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  smoothRoute(const BookRidePassPage()),
                                );
                              },
                              child: const _QuickCard(
                                circleColor: kBlueCircle,
                                icon: Icons.electric_rickshaw_rounded,
                                title: 'Book Now',
                                subtitle: 'On time, every time',
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Fare guide card
                      AnimatedTapWidget(
                        onTap: () {
                          Navigator.push(
                            context,
                            smoothRoute(const CalcFareScreen()),
                          );
                        },
                        child: _FareGuideCard(
                          fareFirst: fareFirst,
                          fareSucceeding: fareSucceeding,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ── PROMO SECTION ────────────────────────────────────
                      Text('Promos & Offers',
                          style: poppins(
                              size: 16,
                              weight: FontWeight.w700,
                              color: kBlack)),
                      const SizedBox(height: 4),
                      Text('Exclusive deals just for you',
                          style: inter(size: 12, color: kLightGray)),
                      const SizedBox(height: 12),
                      _PromoCardRow(),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// ADDED: RIDE COMPLETED CONFIRM DIALOG (stateful so it can show a spinner)
// ═══════════════════════════════════════════════════════════════════════════════

class _RideCompletedDialog extends StatefulWidget {
  final String driverName;
  final String bookingId;
  final DocumentReference notifRef;

  const _RideCompletedDialog({
    required this.driverName,
    required this.bookingId,
    required this.notifRef,
  });

  @override
  State<_RideCompletedDialog> createState() => _RideCompletedDialogState();
}

class _RideCompletedDialogState extends State<_RideCompletedDialog> {
  bool _isConfirming = false;

  Future<void> _confirmCompletion() async {
    if (_isConfirming) return;
    setState(() => _isConfirming = true);

    try {
      // Write completedAt to the booking document
      if (widget.bookingId.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('bookings')
            .doc(widget.bookingId)
            .update({
          'completedAt': FieldValue.serverTimestamp(),
          'status': 'completed',
        });
      }

      // Mark the notification as read
      await widget.notifRef.update({'isRead': true});
    } catch (e) {
      debugPrint('Failed to confirm ride completion: $e');
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 0,
      backgroundColor: kWhite,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Icon circle ───────────────────────────────────────────────
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E).withOpacity(0.12),
                shape: BoxShape.circle,
                border: Border.all(
                    color: const Color(0xFF22C55E).withOpacity(0.35), width: 2),
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF22C55E),
                size: 36,
              ),
            ),
            const SizedBox(height: 18),

            // ── Title ──────────────────────────────────────────────────────
            Text(
              'Ride Completed 🏁',
              style: poppins(size: 18, weight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),

            // ── Subtitle ───────────────────────────────────────────────────
            Text(
              'Your trip with ${widget.driverName} has ended.\nPlease confirm to finalise.',
              style: inter(size: 13, color: kLightGray),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),

            // ── Confirm button ────────────────────────────────────────────
            AnimatedTapWidget(
              onTap: _isConfirming ? null : _confirmCompletion,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: _isConfirming
                      ? const Color(0xFF22C55E).withOpacity(0.6)
                      : const Color(0xFF22C55E),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF22C55E).withOpacity(0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Center(
                  child: _isConfirming
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: kWhite,
                          ),
                        )
                      : Text(
                          'Confirm',
                          style: inter(
                              size: 14, weight: FontWeight.bold, color: kWhite),
                        ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            // ── Dismiss button ────────────────────────────────────────────
            AnimatedTapWidget(
              onTap: _isConfirming ? null : () => Navigator.pop(context),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(
                  color: kLightGrey,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kBorder),
                ),
                child: Center(
                  child: Text(
                    'Dismiss',
                    style: inter(
                        size: 14, weight: FontWeight.w600, color: kLightGray),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// TOP NAVBAR — live notification badge + bottom sheet on tap
// ═══════════════════════════════════════════════════════════════════════════════
class _TopNavBar extends StatelessWidget {
  final int unreadCount;
  final String userName;
  final VoidCallback onNotificationTap;

  const _TopNavBar({
    this.unreadCount = 0,
    required this.userName,
    required this.onNotificationTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SvgPicture.asset('assets/hatodhublogo.svg', height: 30),

              // ── Notification Bell ────────────────────────────────────────
              AnimatedTapWidget(
                onTap: onNotificationTap,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: kLightGrey,
                        shape: BoxShape.circle,
                        border: Border.all(color: kBorder, width: 1.5),
                      ),
                      child: Icon(
                        unreadCount > 0
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_rounded,
                        color: unreadCount > 0 ? kYellow : kBlack,
                        size: 20,
                      ),
                    ),
                    // Red badge — shown when unreadCount > 0
                    if (unreadCount > 0)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE53935),
                            shape: BoxShape.circle,
                            border: Border.all(color: kWhite, width: 1.5),
                          ),
                          child: Center(
                            child: Text(
                              unreadCount > 9 ? '9+' : '$unreadCount',
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w700,
                                color: kWhite,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PASSENGER NOTIFICATIONS BOTTOM SHEET
// ═══════════════════════════════════════════════════════════════════════════════
class _PassNotificationsSheet extends StatelessWidget {
  final String userId;
  final int unreadCount;
  final Future<void> Function() onMarkAllRead;

  const _PassNotificationsSheet({
    required this.userId,
    required this.unreadCount,
    required this.onMarkAllRead,
  });

  String _timeAgo(Timestamp? ts) {
    if (ts == null) return '';
    final diff = DateTime.now().difference(ts.toDate());
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  IconData _iconFor(String? type) {
    switch (type) {
      case 'ride_accepted':
        return Icons.electric_rickshaw_rounded;
      case 'ride_completed':
        return Icons.check_circle_rounded;
      case 'promo':
        return Icons.local_offer_rounded;
      case 'system':
        return Icons.info_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _colorFor(String? type) {
    switch (type) {
      case 'ride_accepted':
        return kYellow;
      case 'ride_completed':
        return const Color(0xFF22C55E);
      case 'promo':
        return const Color(0xFFE53935);
      case 'system':
        return const Color(0xFF5B8DEF);
      default:
        return kLightGray;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: kWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // ── Handle ──────────────────────────────────────────────────────
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFDDDDDD),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),

            // ── Header row ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text('Notifications',
                      style: poppins(size: 18, weight: FontWeight.w700)),
                  const Spacer(),

                  // Mark all read — only shown when unread > 0
                  if (unreadCount > 0) ...[
                    AnimatedTapWidget(
                      onTap: () async => await onMarkAllRead(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: kYellow.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: kYellow.withOpacity(0.4), width: 1),
                        ),
                        child: Text(
                          'Mark all read',
                          style: inter(
                              size: 11,
                              weight: FontWeight.w600,
                              color: kYellow),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],

                  // Close button
                  AnimatedTapWidget(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF4F4F4),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded,
                          size: 16, color: kBlack),
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 16),

            // ── Notification list ───────────────────────────────────────────
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('notifications')
                    .where('userId', isEqualTo: userId)
                    .limit(50)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: CircularProgressIndicator(color: kYellow));
                  }

                  // ── Sort client-side to avoid needing a composite index ──
                  final docs = List.of(snapshot.data?.docs ?? []);
                  docs.sort((a, b) {
                    final aTs = (a.data() as Map<String, dynamic>)['createdAt']
                        as Timestamp?;
                    final bTs = (b.data() as Map<String, dynamic>)['createdAt']
                        as Timestamp?;
                    if (aTs == null && bTs == null) return 0;
                    if (aTs == null) return 1;
                    if (bTs == null) return -1;
                    return bTs.compareTo(aTs);
                  });

                  if (docs.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.notifications_off_rounded,
                              size: 48, color: kLightGray.withOpacity(0.4)),
                          const SizedBox(height: 12),
                          Text('No notifications yet',
                              style: inter(size: 14, color: kLightGray)),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    controller: controller,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final data = docs[i].data() as Map<String, dynamic>;
                      final type = data['type'] as String?;
                      final title = data['title'] as String? ?? '';
                      final body = data['body'] as String? ?? '';
                      final ts = data['createdAt'] as Timestamp?;
                      final isRead = data['isRead'] as bool? ?? true;

                      return Container(
                        color: isRead
                            ? Colors.transparent
                            : kYellow.withOpacity(0.05),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: _colorFor(type).withOpacity(0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(_iconFor(type),
                                    color: _colorFor(type), size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(title,
                                              style: poppins(
                                                  size: 13,
                                                  weight: FontWeight.w600)),
                                        ),
                                        Text(_timeAgo(ts),
                                            style: inter(
                                                size: 10, color: kLightGray)),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(body,
                                        style:
                                            inter(size: 12, color: kLightGray),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis),
                                  ],
                                ),
                              ),
                              if (!isRead)
                                Padding(
                                  padding:
                                      const EdgeInsets.only(left: 8, top: 4),
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: kYellow,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// MAP CARD
// ═══════════════════════════════════════════════════════════════════════════════
class _MapCard extends StatelessWidget {
  final int pedicabCount;
  final bool locationAvailable;
  final Position? myPosition;

  const _MapCard({
    required this.pedicabCount,
    required this.locationAvailable,
    this.myPosition,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasDrivers = pedicabCount > 0;

    return Container(
      height: 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background map
            Image.asset(
              'assets/gmaps_bg.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => CustomPaint(
                painter: _FakeMapPainter(),
              ),
            ),

            // Dim overlay when no drivers
            if (!hasDrivers) Container(color: Colors.black.withOpacity(0.35)),

            // Normal gradient overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    kBlack.withOpacity(0.15),
                  ],
                  stops: const [0.25, 1.0],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Live badge
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: kWhite,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: hasDrivers
                                ? const Color(0xFF22C55E)
                                : const Color(0xFFE53935),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          hasDrivers ? 'Live now' : 'No drivers',
                          style: inter(
                              size: 11, weight: FontWeight.w600, color: kBlack),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  if (hasDrivers) ...[
                    Text(
                      'Pedicab Nearby',
                      style: poppins(
                          size: 22, weight: FontWeight.w800, color: kWhite),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF22C55E).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFF22C55E).withOpacity(0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.electric_rickshaw_rounded,
                                color: Color(0xFF22C55E),
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '$pedicabCount ${pedicabCount == 1 ? 'pedicab' : 'pedicabs'} around you',
                                style: inter(
                                    size: 12,
                                    weight: FontWeight.w600,
                                    color: kWhite),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    AnimatedTapWidget(
                      onTap: () => Navigator.push(
                        context,
                        smoothRoute(myPosition != null
                            ? CheckDriverPassPage.fromPosition(
                                position: myPosition!)
                            : const CheckDriverPassPage()),
                      ),
                      child: Row(
                        children: [
                          Text(
                            'Find a ride',
                            style: poppins(
                              size: 13,
                              weight: FontWeight.w700,
                              color: kYellow,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            color: kYellow,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const Icon(
                      Icons.electric_rickshaw_rounded,
                      color: kWhite,
                      size: 36,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'No Drivers Nearby',
                      style: poppins(
                          size: 20, weight: FontWeight.w800, color: kWhite),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      locationAvailable
                          ? 'No pedicabs within 2 km of you'
                          : 'All drivers are currently offline',
                      style: inter(size: 12, color: kWhite.withOpacity(0.75)),
                    ),
                    const SizedBox(height: 8),
                    AnimatedTapWidget(
                      onTap: () => Navigator.push(
                        context,
                        smoothRoute(myPosition != null
                            ? CheckDriverPassPage.fromPosition(
                                position: myPosition!)
                            : const CheckDriverPassPage()),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: kWhite.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: kWhite.withOpacity(0.4)),
                        ),
                        child: Text(
                          'Check anyway',
                          style: inter(
                              size: 12, weight: FontWeight.w600, color: kWhite),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FakeMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height),
        Paint()..color = const Color(0xFFC8DDB4));

    final road = Paint()
      ..color = kWhite.withOpacity(0.65)
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke;
    final road2 = Paint()
      ..color = kWhite.withOpacity(0.4)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    final block = Paint()
      ..color = kWhite.withOpacity(0.2)
      ..style = PaintingStyle.fill;

    canvas.drawLine(Offset(0, size.height * 0.38),
        Offset(size.width, size.height * 0.38), road);
    canvas.drawLine(Offset(0, size.height * 0.68),
        Offset(size.width, size.height * 0.68), road2);
    canvas.drawLine(Offset(size.width * 0.28, 0),
        Offset(size.width * 0.28, size.height), road);
    canvas.drawLine(Offset(size.width * 0.72, 0),
        Offset(size.width * 0.72, size.height), road2);

    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(size.width * 0.30, size.height * 0.04,
                size.width * 0.40, size.height * 0.30),
            const Radius.circular(5)),
        block);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(size.width * 0.30, size.height * 0.40,
                size.width * 0.40, size.height * 0.24),
            const Radius.circular(5)),
        block);
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ═══════════════════════════════════════════════════════════════════════════════
// QUICK ACTION CARD
// ═══════════════════════════════════════════════════════════════════════════════
class _QuickCard extends StatelessWidget {
  final Color circleColor;
  final IconData icon;
  final String title;
  final String subtitle;

  const _QuickCard({
    required this.circleColor,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: circleColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: circleColor.withOpacity(0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: kWhite, size: 22),
          ),
          const SizedBox(height: 14),
          Text(title,
              style: poppins(size: 14, weight: FontWeight.w700, color: kBlack)),
          const SizedBox(height: 3),
          Text(subtitle, style: inter(size: 11, color: kLightGray)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// FARE GUIDE CARD
// ═══════════════════════════════════════════════════════════════════════════════
class _FareGuideCard extends StatelessWidget {
  final String fareFirst;
  final String fareSucceeding;
  const _FareGuideCard({required this.fareFirst, required this.fareSucceeding});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kDarkCard,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.18),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Fare Guide',
                  style: poppins(
                      size: 17, weight: FontWeight.w700, color: kWhite)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: kWhite.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('Updated 2 days ago',
                    style: inter(size: 10, color: kLightGray)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _FareRow(
            icon: Icons.near_me_rounded,
            label: 'First 3.0 km',
            amount: fareFirst,
          ),
          const SizedBox(height: 8),
          _FareRow(
            icon: Icons.add_road_rounded,
            label: 'Succeeding km',
            amount: fareSucceeding,
          ),
        ],
      ),
    );
  }
}

class _FareRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String amount;
  const _FareRow(
      {required this.icon, required this.label, required this.amount});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: kDarkInner,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: kYellow, size: 17),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: inter(size: 13, weight: FontWeight.w500, color: kWhite)),
          ),
          Text(amount,
              style:
                  poppins(size: 15, weight: FontWeight.w700, color: kYellow)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PROMO CARD ROW — horizontally scrollable
// ═══════════════════════════════════════════════════════════════════════════════

class _PromoData {
  final String title;
  final String description;
  final String badge;
  final Color accentColor;

  const _PromoData({
    required this.title,
    required this.description,
    required this.badge,
    required this.accentColor,
  });
}

class _PromoCardRow extends StatelessWidget {
  static const _promos = [
    _PromoData(
      title: 'Free Ride Voucher',
      description: 'Get your first ride free on weekdays!',
      badge: 'Promo',
      accentColor: Color(0xFFE53935),
    ),
    _PromoData(
      title: '10% Off Booking',
      description: 'Book before 8AM and save 10% on fare.',
      badge: 'Promo',
      accentColor: Color(0xFFE53935),
    ),
    _PromoData(
      title: 'Refer & Earn',
      description: 'Invite friends and earn ₱20 credits each!',
      badge: 'Promo',
      accentColor: Color(0xFFE53935),
    ),
    _PromoData(
      title: 'Student Discount',
      description: 'Show your ID and ride at a discounted fare.',
      badge: 'Promo',
      accentColor: Color(0xFFE53935),
    ),
  ];

  const _PromoCardRow();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 138,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _promos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          return _PromoCard(data: _promos[index]);
        },
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  final _PromoData data;
  const _PromoCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return AnimatedTapWidget(
      onTap: () {
        // TODO: open promo detail
      },
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEBEE),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: data.accentColor.withOpacity(0.22),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: data.accentColor.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: data.accentColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    data.badge,
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: kWhite,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: data.accentColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.local_offer_rounded,
                    color: data.accentColor,
                    size: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              data.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: kBlack,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              data.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: kBlack.withOpacity(0.55),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PASSENGER BOTTOM NAVBAR
// ═══════════════════════════════════════════════════════════════════════════════

class _PassBottomNavBar extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _PassBottomNavBar({
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  State<_PassBottomNavBar> createState() => _PassBottomNavBarState();
}

class _PassBottomNavBarState extends State<_PassBottomNavBar> {
  static final _items = [
    _NavItem(
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
        label: 'Home'),
    _NavItem(
        icon: Icons.star_outline_rounded,
        activeIcon: Icons.star_rounded,
        label: 'Ratings'),
    _NavItem(
        icon: Icons.qr_code_scanner_rounded,
        activeIcon: Icons.qr_code_scanner_rounded,
        label: 'Scan QR',
        isScan: true),
    _NavItem(
        icon: Icons.history_outlined,
        activeIcon: Icons.history_rounded,
        label: 'History'),
    _NavItem(
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_rounded,
        label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: kWhite,
          boxShadow: [
            BoxShadow(
              color: kBlack.withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(8, 10, 8, bottomPad > 0 ? bottomPad : 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(_items.length, (i) {
            final item = _items[i];
            final isActive = widget.selectedIndex == i;

            if (item.isScan) {
              return _AnimatedNavTap(
                onTap: () => widget.onTap(i),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: kYellow,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: kYellow.withOpacity(0.45),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.qr_code_scanner_rounded,
                      color: kWhite, size: 26),
                ),
              );
            }

            return _AnimatedNavTap(
              onTap: () => widget.onTap(i),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isActive ? item.activeIcon : item.icon,
                    size: 24,
                    color: isActive ? kYellow : kLightGray,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    style: isActive
                        ? inter(
                            size: 10,
                            weight: FontWeight.w600,
                            color: kYellow,
                          )
                        : inter(
                            size: 10,
                            weight: FontWeight.w500,
                            color: kLightGray,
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

// ─── Animated tap helper for nav items ────────────────────────────────────────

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

// ─────────────────────────────────────────────────────────────────────────────
// NAV ITEM MODEL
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
