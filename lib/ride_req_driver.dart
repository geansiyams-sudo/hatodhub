// hatodhub/lib/screens/driver/ride_req_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// Ride Requests screen — live Firestore stream of pending ride requests.
// Shows only bookings where status == 'pending'.
// After accepting, navigates to MapDriverPage with the trip route.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_driver.dart';
import 'earnings_driver.dart';
import 'ride_history_driver.dart';
import 'personal_info_driver.dart';
import 'map_driver.dart';

// ─── Ride Request Data Model ───────────────────────────────────────────────

class _RideRequest {
  final String docId;
  final String passengerId;
  final String passengerName;
  final String passengerTag;
  final int passengerCount;
  final double fareAmount;
  final String pickup;
  final String destination;
  final double distanceKm;

  final double? originLat;
  final double? originLng;
  final double? destLat;
  final double? destLng;

  const _RideRequest({
    required this.docId,
    required this.passengerId,
    required this.passengerName,
    required this.passengerTag,
    required this.passengerCount,
    required this.fareAmount,
    required this.pickup,
    required this.destination,
    required this.distanceKm,
    this.originLat,
    this.originLng,
    this.destLat,
    this.destLng,
  });

  factory _RideRequest.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return _RideRequest(
      docId: doc.id,
      passengerId: d['passengerId'] as String? ?? '',
      passengerName: d['passengerName'] as String? ?? 'Unknown',
      passengerTag: d['paymentMethod'] as String? ?? 'Cash',
      passengerCount: (d['passengers'] as num?)?.toInt() ?? 1,
      fareAmount: (d['totalFare'] as num?)?.toDouble() ?? 0.0,
      pickup: d['originName'] as String? ?? 'Unknown pickup',
      destination: d['destName'] as String? ?? 'Unknown destination',
      distanceKm: (d['distanceKm'] as num?)?.toDouble() ?? 0.0,
      originLat: (d['originLat'] as num?)?.toDouble(),
      originLng: (d['originLng'] as num?)?.toDouble(),
      destLat: (d['destLat'] as num?)?.toDouble(),
      destLng: (d['destLng'] as num?)?.toDouble(),
    );
  }
}

// ─── Dashed Line Painter ───────────────────────────────────────────────────

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kYellow
      ..strokeWidth = 1.5;
    double y = 0;
    while (y < size.height) {
      canvas.drawLine(
          Offset(size.width / 2, y), Offset(size.width / 2, y + 4), paint);
      y += 7;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ─── Pulsing Online Dot ────────────────────────────────────────────────────

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.35, end: 1.0).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _anim,
        child: Container(
          width: 8,
          height: 8,
          decoration:
              const BoxDecoration(color: kGreen, shape: BoxShape.circle),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// RIDE REQUEST DRIVER PAGE
// ─────────────────────────────────────────────────────────────────────────────

class RideReqDriverPage extends StatefulWidget {
  const RideReqDriverPage({super.key});

  @override
  State<RideReqDriverPage> createState() => _RideReqDriverPageState();
}

class _RideReqDriverPageState extends State<RideReqDriverPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 0;

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  late final Stream<List<_RideRequest>> _requestsStream;

  @override
  void initState() {
    super.initState();

    _requestsStream = FirebaseFirestore.instance
        .collection('bookings')
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map((doc) => _RideRequest.fromDoc(doc)).toList());

    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 650));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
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
            context, navRoute(const HomeDriverPage(userName: '')));
        break;
      case 1:
        Navigator.pushReplacement(
            context, navRoute(const EarningsDriverPage(userName: '')));
        break;
      case 2:
        setState(() => _activeNav = i);
        break;
      case 3:
        Navigator.pushReplacement(
            context, navRoute(const RideHistoryDriverPage(userName: '')));
        break;
      case 4:
        Navigator.pushReplacement(
            context, navRoute(const PersonalInfoDriverPage(userName: '')));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLightGrey,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Stack(
              children: [
                Column(
                  children: [
                    _AppBar(),
                    Expanded(
                      child: StreamBuilder<List<_RideRequest>>(
                        stream: _requestsStream,
                        builder: (context, snapshot) {
                          return SingleChildScrollView(
                            padding:
                                const EdgeInsets.fromLTRB(kHPad, 16, kHPad, 24),
                            physics: const BouncingScrollPhysics(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _RideRequestHeader(),
                                const SizedBox(height: 14),
                                _buildBody(snapshot),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AsyncSnapshot<List<_RideRequest>> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(
          child: CircularProgressIndicator(color: kYellow),
        ),
      );
    }

    if (snapshot.hasError) {
      return Padding(
        padding: const EdgeInsets.only(top: 60),
        child: Center(
          child: Column(
            children: [
              const Icon(Icons.wifi_off_rounded, size: 48, color: kGrey),
              const SizedBox(height: 12),
              Text('Failed to load requests',
                  style: kPoppins(size: 14, weight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(snapshot.error.toString(),
                  style: kInter(size: 12, color: kGrey),
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    final requests = snapshot.data ?? [];

    if (requests.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 60),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.motorcycle_rounded,
                  size: 56, color: kYellow.withOpacity(0.5)),
              const SizedBox(height: 16),
              Text('No ride requests yet',
                  style: kPoppins(size: 15, weight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('Passengers looking for a ride will appear here',
                  style: kInter(size: 13, color: kGrey),
                  textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    return Column(
      children: requests
          .map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _RideCard(request: r),
              ))
          .toList(),
    );
  }
}

// ── APP BAR ───────────────────────────────────────────────────────────────

class _AppBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: kWhite,
      padding: const EdgeInsets.symmetric(horizontal: kHPad, vertical: 12),
      child: Row(
        children: [
          TapScale(
            onTap: () => Navigator.pushReplacement(
                context, navRoute(const HomeDriverPage(userName: ''))),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: kLightGrey,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: kBlack),
            ),
          ),
          const SizedBox(width: 10),
          SvgPicture.asset(
            'assets/icons/hatodhubonly.svg',
            height: 22,
            colorFilter: const ColorFilter.mode(kBlack, BlendMode.srcIn),
            placeholderBuilder: (_) => Text('HatodHub',
                style: kPoppins(size: 17, weight: FontWeight.bold)),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _PulsingDot(),
                const SizedBox(width: 6),
                Text('Active',
                    style: kInter(
                        size: 12, weight: FontWeight.w600, color: kGreen)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── RIDE REQUEST HEADER ───────────────────────────────────────────────────

class _RideRequestHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ride Request',
                style: kPoppins(size: 18, weight: FontWeight.bold)),
            Text('Passengers looking for a ride near you',
                style: kInter(size: 13, weight: FontWeight.w400, color: kGrey)),
          ],
        ),
        const Spacer(),
        TapScale(
          onTap: () => HapticFeedback.selectionClick(),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kYellow.withOpacity(0.4), width: 1),
            ),
            child: const Icon(Icons.tune_rounded, color: kYellow, size: 20),
          ),
        ),
      ],
    );
  }
}

// ── RIDE CARD ─────────────────────────────────────────────────────────────

class _RideCard extends StatefulWidget {
  final _RideRequest request;
  const _RideCard({required this.request});

  @override
  State<_RideCard> createState() => _RideCardState();
}

class _RideCardState extends State<_RideCard> {
  bool _isLoading = false;

  String get _passengerLabel => widget.request.passengerCount == 1
      ? '1 Passenger'
      : '${widget.request.passengerCount} Passengers';

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: kCardDecoration(
        radius: kRadiusL,
        shadows: [
          BoxShadow(
            color: kBlack.withOpacity(0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          // Passenger info + fare
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: kYellow, width: 2),
                  color: kLightGrey,
                ),
                child: ClipOval(
                  child: Image.asset(
                    'assets/images/user-avatar.png',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.person, size: 22, color: kGrey),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.request.passengerName,
                      style: kPoppins(size: 14, weight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8E8E8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(widget.request.passengerTag,
                        style: kInter(size: 11, color: kGrey)),
                  ),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8E8E8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(_passengerLabel,
                        style: kInter(
                            size: 11, weight: FontWeight.w600, color: kBlack)),
                  ),
                  const SizedBox(height: 4),
                  Text('₱ ${widget.request.fareAmount.toStringAsFixed(1)}',
                      style: kPoppins(
                          size: 20, weight: FontWeight.bold, color: kYellow)),
                  Text('Est. Earnings', style: kInter(size: 11, color: kGrey)),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),
          Divider(color: kBorder, thickness: 1),
          const SizedBox(height: 10),

          // Route section
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: kYellow.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                  border:
                      Border.all(color: kYellow.withOpacity(0.35), width: 1),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.radio_button_checked_rounded,
                        size: 14, color: kYellow),
                    SizedBox(
                      width: 2,
                      height: 18,
                      child: CustomPaint(painter: _DashedLinePainter()),
                    ),
                    const Icon(Icons.location_on_rounded,
                        size: 14, color: kYellow),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.request.pickup,
                        style: kPoppins(size: 13, weight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('${widget.request.distanceKm.toStringAsFixed(2)} km',
                        style: kInter(size: 11, color: kGrey)),
                    const SizedBox(height: 10),
                    Text(widget.request.destination,
                        style: kPoppins(size: 13, weight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Accept button
          TapScale(
            onTap: _isLoading ? () {} : () => _acceptRide(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                color: _isLoading ? kYellow.withOpacity(0.6) : kYellow,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: kYellow.withOpacity(0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: kWhite,
                          strokeWidth: 2,
                        ),
                      )
                    : Text('Accept Ride',
                        style: kInter(size: 13, weight: FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _acceptRide(BuildContext context) async {
    HapticFeedback.mediumImpact();

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No logged-in driver found. Please log in again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // ✅ Save navigator BEFORE any awaits — the widget will be disposed
    // when Firestore updates the booking status from 'pending' to 'accepted',
    // causing the StreamBuilder to remove this card from the list.
    final navigator = Navigator.of(context);

    setState(() => _isLoading = true);

    try {
      // 1. Fetch driver profile
      final driverDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();

      if (!driverDoc.exists) {
        throw Exception('Driver profile not found in Firestore.');
      }

      final driverData = driverDoc.data() as Map<String, dynamic>;

      // 2. Update booking status + driver info
      await FirebaseFirestore.instance
          .collection('bookings')
          .doc(widget.request.docId)
          .update({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
        'driverId': currentUser.uid,
        'driverUid': driverData['uid'] ?? currentUser.uid,
        'driverName': driverData['fullName'] ?? '',
        'driverEmail': driverData['email'] ?? currentUser.email ?? '',
        'driverPhone': driverData['phone'] ?? '',
        'driverAccountType': driverData['accountType'] ?? 'Driver',
        'driverLatitude': driverData['latitude'] ?? 0.0,
        'driverLongitude': driverData['longitude'] ?? 0.0,
        'driverIsOnline': driverData['isOnline'] ?? true,
        'driverLastUpdated': driverData['lastUpdated'],
        'driverCreatedAt': driverData['createdAt'],
      });

      // 3. Send notification to passenger
      await FirebaseFirestore.instance.collection('notifications').add({
        'userId': widget.request.passengerId,
        'title': 'Driver Accepted Your Ride!',
        'body':
            '${driverData['fullName'] ?? 'Your driver'} is on the way to pick you up.',
        'type': 'ride_accepted',
        'bookingId': widget.request.docId,
        'driverName': driverData['fullName'] ?? '',
        'driverPhone': driverData['phone'] ?? '',
        'isRead': false,
        'tripAcknowledged': null,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 4. Navigate using the saved navigator — works even if widget is disposed
      navigator.pushReplacement(
        navRoute(
          MapDriverPage(
            bookingId: widget.request.docId,
            passengerName: widget.request.passengerName,
            pickup: widget.request.pickup,
            destination: widget.request.destination,
            distanceKm: widget.request.distanceKm,
            fareAmount: widget.request.fareAmount,
            driverName: driverData['fullName'] ?? '',
            originLat: widget.request.originLat,
            originLng: widget.request.originLng,
            destLat: widget.request.destLat,
            destLng: widget.request.destLng,
          ),
        ),
      );
    } catch (e, stack) {
      debugPrint('❌ Error in _acceptRide: $e');
      debugPrint('❌ Stack: $stack');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to accept ride: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

// ── BOTTOM SECTION ────────────────────────────────────────────────────────

class _BottomSection extends StatelessWidget {
  final int activeNav;
  final ValueChanged<int> onNavTap;

  const _BottomSection({
    required this.activeNav,
    required this.onNavTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            kLightGrey.withOpacity(0.0),
            kWhite,
          ],
          stops: const [0.0, 0.3],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 20, bottom: 10),
            child: Align(
              alignment: Alignment.centerRight,
              child: TapScale(
                onTap: () => HapticFeedback.lightImpact(),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: kYellow,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: kYellow.withOpacity(0.45),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.chat_bubble_rounded,
                      color: kWhite, size: 22),
                ),
              ),
            ),
          ),
          HatodHubNavBar(
            selectedIndex: activeNav,
            onTap: onNavTap,
          ),
        ],
      ),
    );
  }
}
