// hatodhub/lib/screens/driver/home_driver.dart

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hatodhub/rating_system.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'package:hatodhub/voucher_driver.dart';
import 'earnings_driver.dart';
import 'ride_history_driver.dart';
import 'personal_info_driver.dart';
import 'ride_req_driver.dart';
import 'rating_system.dart';
import 'map_driver.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'drivers_rating.dart';

// ═══════════════════════════════════════════════════════════════════════════
class HomeDriverPage extends StatefulWidget {
  final String userName;
  const HomeDriverPage({super.key, required this.userName});

  @override
  State<HomeDriverPage> createState() => _HomeDriverPageState();
}

class _HomeDriverPageState extends State<HomeDriverPage> {
  int _selectedNav = 0;
  bool _isOnline = true;

  StreamSubscription<Position>? _locationSub;
  String? _driverUid;

  String _displayName = '';
  String _todayEarnings = '₱0.00';
  int _tripCount = 0;
  final String _onlineTime = '0h 0m';
  int _bronzeTrips = 0;
  int _tripsToSilver = 23;

  int _unreadCount = 0;

  StreamSubscription<DocumentSnapshot>? _userSub;
  StreamSubscription<QuerySnapshot>? _bookingsSub;
  StreamSubscription<QuerySnapshot>? _notifSub;

  int _pendingRequestCount = 0;
  StreamSubscription<QuerySnapshot>? _pendingRidesSub;

  @override
  void initState() {
    super.initState();
    _driverUid = FirebaseAuth.instance.currentUser?.uid;
    _loadDriverData();
    _listenUnreadNotifications();
    _listenPendingRideRequests();

    if (_isOnline && _driverUid != null) {
      _writeLocationOnce(_driverUid!); // ← write immediately on load
      _startSharingLocation(_driverUid!);
    }
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _userSub?.cancel();
    _bookingsSub?.cancel();
    _notifSub?.cancel();
    _pendingRidesSub?.cancel();
    super.dispose();
  }

  // ── Load driver profile + stats ───────────────────────────────────────────
  void _loadDriverData() {
    if (_driverUid == null) return;

    // ── Profile listener ───────────────────────────────────────────────────
    _userSub = FirebaseFirestore.instance
        .collection('users')
        .doc(_driverUid)
        .snapshots()
        .listen((doc) {
      if (!doc.exists || !mounted) return;
      final data = doc.data()!;
      final fullName = (data['fullName'] ?? '').toString().trim();
      setState(() {
        _displayName = fullName.isEmpty ? widget.userName : fullName;
      });
    });

    // ── Bookings listener ──────────────────────────────────────────────────
    _bookingsSub = FirebaseFirestore.instance
        .collection('bookings')
        .where('driverId', isEqualTo: _driverUid)
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;

      final now = DateTime.now();
      final startOfToday = DateTime(now.year, now.month, now.day);

      int completedTrips = 0;
      double todayTotal = 0.0;

      for (final doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;

        // ── Count only completed rides (by status OR completedAt) ──────
        final status = (data['status'] ?? '').toString().toLowerCase();
        final completedAt = data['completedAt'] as Timestamp?;
        final isCompleted = status == 'completed' || completedAt != null;

        if (!isCompleted) continue;

        completedTrips++;

        // ── Today's earnings: check completedAt first, fall back to createdAt
        final Timestamp? ts = completedAt ??
            data['updatedAt'] as Timestamp? ??
            data['createdAt'] as Timestamp?;

        if (ts != null && !ts.toDate().isBefore(startOfToday)) {
          final fareRaw = data['totalFare'] ?? data['fare'] ?? 0;
          todayTotal += (fareRaw as num).toDouble();
        }
      }

      setState(() {
        _tripCount = completedTrips;
        _bronzeTrips = completedTrips;
        _tripsToSilver = (23 - completedTrips).clamp(0, 23);
        _todayEarnings = '₱${todayTotal.toStringAsFixed(2)}';
      });

      debugPrint(
          'Completed trips: $completedTrips | Today earnings: $todayTotal');
    }, onError: (e) {
      debugPrint('Bookings stream error: $e');
    });
  }

  // ── Listen for unread notifications ──────────────────────────────────────
  // FIX: badge count stays until driver manually marks as read
  void _listenUnreadNotifications() {
    if (_driverUid == null) return;
    _notifSub = FirebaseFirestore.instance
        .collection('users')
        .doc(_driverUid)
        .collection('notifications')
        .where('read', isEqualTo: false)
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      setState(() => _unreadCount = snapshot.docs.length);
    });
  }

  // ── Listen for PENDING ride requests targeting this driver ────────────────
  void _listenPendingRideRequests() {
    if (_driverUid == null) return;
    _pendingRidesSub = FirebaseFirestore.instance
        .collection('bookings')
        .where('driverId', isEqualTo: _driverUid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snapshot) {
      if (!mounted) return;
      final newCount = snapshot.docs.length;

      if (newCount > _pendingRequestCount && _pendingRequestCount >= 0) {
        if (_pendingRequestCount > 0 || newCount > 0) {
          final latestDoc =
              snapshot.docs.isNotEmpty ? snapshot.docs.first : null;
          if (latestDoc != null && newCount > _pendingRequestCount) {
            _showIncomingRideAlert(latestDoc.data(), latestDoc.id);
          }
        }
      }

      setState(() => _pendingRequestCount = newCount);
    });
  }

  // ── In-app alert for new incoming ride ───────────────────────────────────
  void _showIncomingRideAlert(Map<String, dynamic> data, String bookingId) {
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _IncomingRideAlert(
        data: data,
        bookingId: bookingId,
        driverUid: _driverUid!,
      ),
    );
  }

  // ── Mark all notifications as read (called only from sheet button) ────────
  Future<void> _markAllNotificationsRead() async {
    if (_driverUid == null) return;
    final batch = FirebaseFirestore.instance.batch();
    final unread = await FirebaseFirestore.instance
        .collection('users')
        .doc(_driverUid)
        .collection('notifications')
        .where('read', isEqualTo: false)
        .get();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'read': true});
    }
    await batch.commit();
  }

  // FIX: no longer calls _markAllNotificationsRead() automatically —
  // badge stays until driver presses "Mark all read" inside the sheet
  void _openNotificationsSheet() {
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NotificationsSheet(
        driverUid: _driverUid!,
        unreadCount: _unreadCount,
        onMarkAllRead: _markAllNotificationsRead,
      ),
    );
  }

  Future<void> _writeLocationOnce(String driverUid) async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(driverUid)
          .update({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'isOnline': true,
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Failed to write initial location: $e');
    }
  }

  // ── Location helpers ──────────────────────────────────────────────────────
  void _startSharingLocation(String driverUid) {
    _locationSub?.cancel();
    _locationSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((Position position) {
      FirebaseFirestore.instance.collection('users').doc(driverUid).update({
        'accountType': 'Driver',
        'isOnline': true,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'lastUpdated': FieldValue.serverTimestamp(),
      });
    });
  }

  void _stopSharingLocation(String driverUid) {
    _locationSub?.cancel();
    _locationSub = null;
    FirebaseFirestore.instance.collection('users').doc(driverUid).update({
      'isOnline': false,
      'lastUpdated': FieldValue.serverTimestamp(),
    });
  }

  void _handleNavTap(int i) {
    if (i == _selectedNav) return;
    switch (i) {
      case 0:
        break;
      case 1:
        Navigator.pushReplacement(
            context, navRoute(EarningsDriverPage(userName: _displayName)));
        break;
      case 2:
        Navigator.pushReplacement(
            context, navRoute(DriversRatingPage(userName: _displayName)));
        break;
      case 3:
        Navigator.pushReplacement(
            context, navRoute(RideHistoryDriverPage(userName: _displayName)));
        break;
      case 4:
        Navigator.pushReplacement(
            context, navRoute(PersonalInfoDriverPage(userName: _displayName)));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalBadge = _unreadCount + _pendingRequestCount;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F4),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 70),
        child: TapScale(
          onTap: () {},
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
            child:
                const Icon(Icons.chat_bubble_rounded, color: kWhite, size: 22),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: HatodHubNavBar(
        selectedIndex: _selectedNav,
        onTap: _handleNavTap,
      ),
      body: Column(
        children: [
          _TopBar(
            driverName: _displayName.isEmpty ? widget.userName : _displayName,
            unreadCount: totalBadge,
            onNotificationTap: _openNotificationsSheet,
            pendingRides: _pendingRequestCount,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(kHPad, 20, kHPad, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _EarningsCard(
                    earnings: _todayEarnings,
                    isOnline: _isOnline,
                    onToggle: (v) {
                      setState(() => _isOnline = v);
                      if (_driverUid != null) {
                        if (v)
                          _startSharingLocation(_driverUid!);
                        else
                          _stopSharingLocation(_driverUid!);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TapScale(
                          onTap: () {},
                          child: _StatCard(
                            icon: Icons.route_rounded,
                            value: '$_tripCount',
                            label: 'TRIPS',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.map_rounded,
                          value: _onlineTime,
                          label: 'ONLINE',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text('NEARBY OPPORTUNITY',
                      style: kInter(
                          size: 11, weight: FontWeight.w700, color: kGrey)),
                  const SizedBox(height: 10),
                  _NearbyCard(),
                  const SizedBox(height: 22),
                  Text('DRIVER STATUS',
                      style: kInter(
                          size: 11, weight: FontWeight.w700, color: kGrey)),
                  const SizedBox(height: 10),
                  _DriverStatusCard(
                    trips: _bronzeTrips,
                    tripsToSilver: _tripsToSilver,
                  ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// INCOMING RIDE ALERT
// ═══════════════════════════════════════════════════════════════════════════
class _IncomingRideAlert extends StatelessWidget {
  final Map<String, dynamic> data;
  final String bookingId;
  final String driverUid;

  const _IncomingRideAlert({
    required this.data,
    required this.bookingId,
    required this.driverUid,
  });

  Future<void> _respond(BuildContext context, String newStatus) async {
    await FirebaseFirestore.instance
        .collection('bookings')
        .doc(bookingId)
        .update({
      'status': newStatus,
      'respondedAt': FieldValue.serverTimestamp(),
      if (newStatus == 'accepted') 'acceptedAt': FieldValue.serverTimestamp(),
    });

    final notifSnap = await FirebaseFirestore.instance
        .collection('users')
        .doc(driverUid)
        .collection('notifications')
        .where('bookingId', isEqualTo: bookingId)
        .limit(1)
        .get();
    if (notifSnap.docs.isNotEmpty) {
      await notifSnap.docs.first.reference.update({'read': true});
    }

    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final passengerName = data['passengerName'] as String? ?? 'Passenger';
    final origin = data['originName'] as String? ?? 'Unknown pickup';
    final dest = data['destName'] as String? ?? 'Unknown destination';
    final fare = (data['totalFare'] as num?)?.toDouble() ?? 0.0;
    final passengers = data['passengers'] as int? ?? 1;

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: kBlack.withOpacity(0.18),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: kYellow,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: kWhite.withOpacity(0.25),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.electric_rickshaw_rounded,
                      color: kWhite, size: 22),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('New Ride Request!',
                        style: kPoppins(
                            size: 16, weight: FontWeight.w700, color: kWhite)),
                    Text('Tap to accept or decline',
                        style:
                            kInter(size: 11, color: kWhite.withOpacity(0.8))),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kLightGrey,
                        border: Border.all(color: kBorder, width: 1.5),
                      ),
                      child: const Icon(Icons.person_rounded,
                          size: 22, color: kGrey),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(passengerName,
                              style:
                                  kPoppins(size: 14, weight: FontWeight.w700)),
                          Text('$passengers passenger(s)',
                              style: kInter(size: 11, color: kGrey)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: kYellow.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: kYellow.withOpacity(0.4), width: 1),
                      ),
                      child: Text(
                        '₱${fare.toStringAsFixed(0)}',
                        style: kPoppins(
                            size: 15, weight: FontWeight.w800, color: kYellow),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 14),
                _RouteRow(
                  icon: Icons.radio_button_checked_rounded,
                  iconColor: kYellow,
                  label: 'PICKUP',
                  value: origin,
                ),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Container(
                    width: 2,
                    height: 20,
                    color: kYellow.withOpacity(0.35),
                  ),
                ),
                const SizedBox(height: 2),
                _RouteRow(
                  icon: Icons.location_on_rounded,
                  iconColor: kGrey,
                  label: 'DROP-OFF',
                  value: dest,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _respond(context, 'declined'),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: kRed, width: 1.5),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text('Decline',
                            style: kPoppins(
                                size: 13,
                                weight: FontWeight.w700,
                                color: kRed)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () => _respond(context, 'accepted'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kYellow,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text('Accept Ride',
                            style: kPoppins(
                                size: 13,
                                weight: FontWeight.w700,
                                color: kWhite)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _RouteRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: kInter(
                      size: 9.5,
                      weight: FontWeight.w700,
                      color: kBlack.withOpacity(0.4))),
              const SizedBox(height: 1),
              Text(value,
                  style: kInter(size: 12.5, weight: FontWeight.w500),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// TOP BAR
// ═══════════════════════════════════════════════════════════════════════════
class _TopBar extends StatelessWidget {
  final String driverName;
  final int unreadCount;
  final int pendingRides;
  final VoidCallback onNotificationTap;

  const _TopBar({
    required this.driverName,
    required this.unreadCount,
    required this.onNotificationTap,
    required this.pendingRides,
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
          padding: const EdgeInsets.symmetric(horizontal: kHPad, vertical: 12),
          child: Row(
            children: [
              TapScale(
                onTap: () {},
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: kYellow, width: 2),
                    boxShadow: [
                      BoxShadow(
                          color: kYellow.withOpacity(0.25), blurRadius: 8),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/user_avatar.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: const Color(0xFFF0F0F0),
                        child: const Icon(Icons.person_rounded, size: 22),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SvgPicture.asset('assets/hatodhublogo.svg', height: 28),
              const Spacer(),

              // ── Notification bell ──────────────────────────────────────
              TapScale(
                onTap: onNotificationTap,
                child: Stack(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF4F4F4),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        pendingRides > 0
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_outlined,
                        color: pendingRides > 0 ? kYellow : kBlack,
                        size: 22,
                      ),
                    ),
                    // FIX: badge is always shown when unreadCount > 0
                    // and only cleared when the driver taps "Mark all read"
                    if (unreadCount > 0)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          constraints:
                              const BoxConstraints(minWidth: 16, minHeight: 16),
                          decoration: BoxDecoration(
                            color: pendingRides > 0 ? kYellow : kRed,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            unreadCount > 9 ? '9+' : '$unreadCount',
                            style: kInter(
                                size: 8,
                                weight: FontWeight.w700,
                                color: kWhite),
                            textAlign: TextAlign.center,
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

// ═══════════════════════════════════════════════════════════════════════════
// NOTIFICATIONS BOTTOM SHEET
// FIX: accepts unreadCount + onMarkAllRead callback
//      Badge is NOT cleared on open — driver must tap "Mark all read"
// ═══════════════════════════════════════════════════════════════════════════
class _NotificationsSheet extends StatelessWidget {
  final String driverUid;
  final int unreadCount;
  final Future<void> Function() onMarkAllRead;

  const _NotificationsSheet({
    required this.driverUid,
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
      case 'ride_request':
        return Icons.electric_rickshaw_rounded;
      case 'payment':
        return Icons.payments_rounded;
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
      case 'ride_request':
        return kYellow;
      case 'payment':
        return kGreen;
      case 'promo':
        return kOrange;
      case 'system':
        return const Color(0xFF5B8DEF);
      default:
        return kGrey;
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
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: const Color(0xFFDDDDDD),
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: kHPad),
              child: Row(
                children: [
                  Text('Notifications',
                      style: kPoppins(
                          size: 18, weight: FontWeight.w700, color: kBlack)),
                  const Spacer(),

                  // ── FIX: "Mark all read" button — only shown when there are unread ──
                  if (unreadCount > 0) ...[
                    TapScale(
                      onTap: () async {
                        await onMarkAllRead();
                      },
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
                          style: kInter(
                              size: 11,
                              weight: FontWeight.w600,
                              color: kYellow),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],

                  TapScale(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F4F4),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close_rounded,
                          size: 16, color: kBlack),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Divider(height: 16),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(driverUid)
                    .collection('notifications')
                    .orderBy('createdAt', descending: true)
                    .limit(50)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.notifications_off_rounded,
                              size: 48, color: kGrey.withOpacity(0.4)),
                          const SizedBox(height: 12),
                          Text('No notifications yet',
                              style: kInter(size: 14, color: kGrey)),
                        ],
                      ),
                    );
                  }
                  return ListView.separated(
                    controller: controller,
                    padding: const EdgeInsets.symmetric(
                        horizontal: kHPad, vertical: 8),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final data = docs[i].data() as Map<String, dynamic>;
                      final type = data['type'] as String?;
                      final title = data['title'] as String? ?? '';
                      final body = data['body'] as String? ?? '';
                      final ts = data['createdAt'] as Timestamp?;
                      final isRead = data['read'] as bool? ?? true;

                      final isRideRequest = type == 'ride_request';
                      final fare = isRideRequest
                          ? (data['fare'] as num?)?.toDouble()
                          : null;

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
                                              style: kPoppins(
                                                  size: 13,
                                                  weight: FontWeight.w600,
                                                  color: kBlack)),
                                        ),
                                        Text(_timeAgo(ts),
                                            style:
                                                kInter(size: 10, color: kGrey)),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(body,
                                        style: kInter(size: 12, color: kGrey),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis),
                                    if (isRideRequest && fare != null) ...[
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: kYellow.withOpacity(0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                              color: kYellow.withOpacity(0.3)),
                                        ),
                                        child: Text(
                                          '₱${fare.toStringAsFixed(0)} fare',
                                          style: kInter(
                                              size: 10,
                                              weight: FontWeight.w600,
                                              color: kYellow),
                                        ),
                                      ),
                                    ],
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

// ═══════════════════════════════════════════════════════════════════════════
// EARNINGS CARD
// ═══════════════════════════════════════════════════════════════════════════
class _EarningsCard extends StatelessWidget {
  final String earnings;
  final bool isOnline;
  final ValueChanged<bool> onToggle;

  const _EarningsCard({
    required this.earnings,
    required this.isOnline,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: kCardDecoration(
        color: kWhite,
        radius: kRadiusL,
        shadows: [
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("TODAY'S EARNINGS",
                  style: kInter(
                      size: 10, weight: FontWeight.w700, color: kYellow)),
              TapScale(
                onTap: () => onToggle(!isOnline),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isOnline
                        ? kGreen.withOpacity(0.12)
                        : kGrey.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isOnline ? kGreen : kGrey,
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isOnline ? kGreen : kGrey,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(isOnline ? 'Online' : 'Offline',
                          style: kInter(
                              size: 11,
                              weight: FontWeight.w600,
                              color: isOnline ? kGreen : kGrey)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(earnings,
              style:
                  kPoppins(size: 36, weight: FontWeight.w800, color: kBlack)),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: kGreen.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.trending_up_rounded,
                    color: kGreen, size: 13),
              ),
              const SizedBox(width: 6),
              Text('+12% FROM YESTERDAY',
                  style:
                      kInter(size: 11, weight: FontWeight.w600, color: kGreen)),
            ],
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// STAT CARD
// ═══════════════════════════════════════════════════════════════════════════
class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: kCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: kYellow, size: 20),
          ),
          const SizedBox(height: 12),
          Text(value,
              style:
                  kPoppins(size: 26, weight: FontWeight.w800, color: kBlack)),
          const SizedBox(height: 2),
          Text(label,
              style: kInter(size: 10, weight: FontWeight.w700, color: kGrey)),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// NEARBY OPPORTUNITY CARD
// ═══════════════════════════════════════════════════════════════════════════
class _NearbyCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: kCardDecoration(
        radius: kRadiusL,
        shadows: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusL),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 140,
              width: double.infinity,
              child: Image.asset(
                'assets/nearby_location.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF3B5998), Color(0xFF192f6a)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: const Size(double.infinity, 140),
                        painter: _FakeMapPainter(
                            roadColor: Colors.white.withOpacity(0.2)),
                      ),
                      Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: kYellow,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                  color: kYellow.withOpacity(0.5),
                                  blurRadius: 12),
                            ],
                          ),
                          child: const Icon(Icons.location_on_rounded,
                              color: kWhite, size: 22),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              width: double.infinity,
              color: kWhite,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text('DNSC, Brgy. New Visayas',
                            style: kPoppins(
                                size: 15,
                                weight: FontWeight.w700,
                                color: kBlack)),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: kOrange.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: kOrange.withOpacity(0.4), width: 1),
                        ),
                        child: Text('High Demand',
                            style: kInter(
                                size: 10,
                                weight: FontWeight.w700,
                                color: kOrange)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text('1.2 km away',
                          style: kInter(size: 12, color: kGrey)),
                      const SizedBox(width: 12),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                            color: kGreen, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text('Active Surge',
                          style: kInter(
                              size: 12,
                              weight: FontWeight.w600,
                              color: kGreen)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TapScale(
                      onTap: () => Navigator.push(
                          context, smoothRoute(const RideReqDriverPage())),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('View Ride Request',
                              style: kPoppins(
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: kYellow)),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_forward_rounded,
                              color: kYellow, size: 15),
                        ],
                      ),
                    ),
                  ),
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
  final Color roadColor;
  const _FakeMapPainter({required this.roadColor});

  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = roadColor
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke;
    final road2 = Paint()
      ..color = roadColor.withOpacity(0.5)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, size.height * 0.4),
        Offset(size.width, size.height * 0.4), road);
    canvas.drawLine(Offset(0, size.height * 0.7),
        Offset(size.width, size.height * 0.7), road2);
    canvas.drawLine(Offset(size.width * 0.25, 0),
        Offset(size.width * 0.25, size.height), road);
    canvas.drawLine(Offset(size.width * 0.65, 0),
        Offset(size.width * 0.65, size.height), road2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ═══════════════════════════════════════════════════════════════════════════
// DRIVER STATUS CARD
// ═══════════════════════════════════════════════════════════════════════════
class _DriverStatusCard extends StatelessWidget {
  final int trips;
  final int tripsToSilver;

  const _DriverStatusCard({
    required this.trips,
    required this.tripsToSilver,
  });

  @override
  Widget build(BuildContext context) {
    final total = trips + tripsToSilver;
    final progress = total > 0 ? trips / total : 0.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: kCardDecoration(
        borderColor: kYellow.withOpacity(0.55),
        borderWidth: 1.5,
        shadows: [
          BoxShadow(
            color: kYellow.withOpacity(0.10),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFCD7F32), Color(0xFFE8A55B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFCD7F32).withOpacity(0.40),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(Icons.workspace_premium_rounded,
                    color: kWhite, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bronze Tier Artisan',
                        style: kPoppins(
                            size: 16, weight: FontWeight.w700, color: kBlack)),
                    const SizedBox(height: 4),
                    Text('$trips Trips  •  $tripsToSilver to Silver',
                        style: kInter(size: 12, color: kGrey)),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: const Color(0xFFEEEEEE),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFCD7F32)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const VoucherDriverPage()),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kYellow,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
              child: Text('View Rewards',
                  style: kPoppins(
                      size: 13, weight: FontWeight.w700, color: kWhite)),
            ),
          ),
        ],
      ),
    );
  }
}
