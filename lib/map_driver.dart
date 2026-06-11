// hatodhub/lib/screens/driver/map_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// Map screen shown to the driver after accepting a ride.
// Receives the accepted trip's pickup, destination, fare, and distance.
// Styled to match home_driver.dart conventions (kYellow, kWhite, kPoppins, etc.)
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // ← ADDED
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_driver.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ROUTE PAINTER — thick blue polyline with coloured endpoint dots
// ─────────────────────────────────────────────────────────────────────────────

class _RoutePainter extends CustomPainter {
  final List<Offset> points;
  const _RoutePainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final shadowPaint = Paint()
      ..color = const Color(0xFF3A5BCC).withOpacity(0.22)
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final routePaint = Paint()
      ..color = const Color(0xFF3A5BCC)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(path, shadowPaint);
    canvas.drawPath(path, routePaint);

    // Start dot — green
    canvas.drawCircle(points.first, 9, Paint()..color = kGreen);
    canvas.drawCircle(
        points.first,
        9,
        Paint()
          ..color = kWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);

    // End dot — yellow
    canvas.drawCircle(points.last, 9, Paint()..color = kYellow);
    canvas.drawCircle(
        points.last,
        9,
        Paint()
          ..color = kWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
  }

  @override
  bool shouldRepaint(covariant _RoutePainter old) => old.points != points;
}

// ─────────────────────────────────────────────────────────────────────────────
// TRIANGLE PAINTER — callout pointer for driver marker
// ─────────────────────────────────────────────────────────────────────────────

class _TrianglePainter extends CustomPainter {
  final Color color;
  const _TrianglePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// MAP GRID PAINTER — fallback background when no map asset is available
// ─────────────────────────────────────────────────────────────────────────────

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = kWhite
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    final minor = Paint()
      ..color = const Color(0xFFEEEEEE)
      ..strokeWidth = 3;

    for (double y = 0; y < size.height; y += size.height / 7) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), road);
    }
    for (double x = 0; x < size.width; x += size.width / 5) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), road);
    }
    for (double y = 0; y < size.height; y += size.height / 20) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), minor);
    }
    for (double x = 0; x < size.width; x += size.width / 14) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), minor);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// DASHED DIVIDER — matches the style used in ride_req_driver
// ─────────────────────────────────────────────────────────────────────────────

class _DashedDivider extends CustomPainter {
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

// ─────────────────────────────────────────────────────────────────────────────
// MAP DRIVER PAGE
// ─────────────────────────────────────────────────────────────────────────────

class MapDriverPage extends StatefulWidget {
  final String bookingId;
  final String passengerName;
  final String pickup;
  final String destination;
  final double distanceKm;
  final double fareAmount;
  final String driverName;
  final double? originLat;
  final double? originLng;
  final double? destLat;
  final double? destLng;

  const MapDriverPage({
    super.key,
    required this.bookingId,
    required this.passengerName,
    required this.pickup,
    required this.destination,
    required this.distanceKm,
    required this.fareAmount,
    required this.driverName,
    this.originLat,
    this.originLng,
    this.destLat,
    this.destLng,
  });

  @override
  State<MapDriverPage> createState() => _MapDriverPageState();
}

class _MapDriverPageState extends State<MapDriverPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  // ── ADDED: track whether the complete-trip write is in progress ──────────
  bool _isCompletingTrip = false;

  @override
  void initState() {
    super.initState();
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

  // ── ADDED: write ride_completed notification then navigate ───────────────
  Future<void> _completeTrip() async {
    if (_isCompletingTrip) return;
    setState(() => _isCompletingTrip = true);

    HapticFeedback.mediumImpact();

    try {
      // 1. Look up the booking to get the passenger's userId
      final bookingSnap = await FirebaseFirestore.instance
          .collection('bookings')
          .doc(widget.bookingId)
          .get();

      if (bookingSnap.exists) {
        final bookingData = bookingSnap.data() as Map<String, dynamic>;
        final passengerId = bookingData['passengerId'] as String? ?? '';

        if (passengerId.isNotEmpty) {
          // 2. Write the ride_completed notification for the passenger
          await FirebaseFirestore.instance.collection('notifications').add({
            'userId': passengerId,
            'type': 'ride_completed',
            'title': 'Ride Completed 🏁',
            'body':
                'Your trip with ${widget.driverName} has ended. Please confirm to finalise.',
            'bookingId': widget.bookingId,
            'driverName': widget.driverName,
            'isRead': false,
            'popupShown': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }
    } catch (e) {
      debugPrint('Failed to write ride_completed notification: $e');
    }

    if (mounted) {
      Navigator.pushReplacement(
        context,
        navRoute(const HomeDriverPage(userName: '')),
      );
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
            child: Column(
              children: [
                _buildTopBar(context),
                Expanded(child: _buildMapView()),
                _buildTripSheet(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── TOP BAR ──────────────────────────────────────────────────────────────

  Widget _buildTopBar(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        boxShadow: [
          BoxShadow(
            color: kBlack.withOpacity(0.07),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: kHPad, vertical: 12),
      child: Row(
        children: [
          TapScale(
            onTap: () => Navigator.maybePop(context),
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
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                      color: kGreen, shape: BoxShape.circle),
                ),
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

  // ── MAP VIEW ──────────────────────────────────────────────────────────────

  Widget _buildMapView() {
    return LayoutBuilder(builder: (context, constraints) {
      final w = constraints.maxWidth;
      final h = constraints.maxHeight;

      final routePoints = [
        Offset(w * 0.30, h * 0.88), // pickup  (bottom)
        Offset(w * 0.33, h * 0.76),
        Offset(w * 0.38, h * 0.63),
        Offset(w * 0.44, h * 0.50),
        Offset(w * 0.50, h * 0.38),
        Offset(w * 0.55, h * 0.25),
        Offset(w * 0.62, h * 0.12), // destination (top)
      ];

      final startPt = routePoints.first;
      final endPt = routePoints.last;

      return Stack(
        children: [
          // Map background
          Positioned.fill(
            child: Image.asset(
              'assets/gmaps_sample_bg.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: const Color(0xFFF0EDE6),
                child:
                    CustomPaint(painter: _MapGridPainter(), size: Size(w, h)),
              ),
            ),
          ),

          // Route overlay
          Positioned.fill(
            child: CustomPaint(painter: _RoutePainter(routePoints)),
          ),

          // PICKUP label
          Positioned(
            left: (startPt.dx - 20).clamp(8.0, w - 175.0),
            top: startPt.dy - 72,
            child: _locationBubble(
              tag: 'PICKUP',
              name: widget.pickup,
              tagColor: kGreen,
              icon: Icons.radio_button_checked_rounded,
            ),
          ),

          // DESTINATION label
          Positioned(
            left: (endPt.dx - 20).clamp(8.0, w - 175.0),
            top: endPt.dy + 14,
            child: _locationBubble(
              tag: 'DROP-OFF',
              name: widget.destination,
              tagColor: kYellow,
              icon: Icons.location_on_rounded,
            ),
          ),

          // Driver marker
          Positioned(
            left: w * 0.36,
            top: h * 0.46,
            child: _driverMarker(),
          ),

          // Distance chip
          Positioned(
            left: 16,
            top: h * 0.30,
            child: _infoChip(
              icon: Icons.straighten_rounded,
              primary: '${widget.distanceKm.toStringAsFixed(1)} km',
              secondary: 'Total distance',
            ),
          ),

          // My-location button
          Positioned(
            right: 16,
            bottom: 16,
            child: TapScale(
              onTap: () => HapticFeedback.lightImpact(),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: kWhite,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: kBlack.withOpacity(0.15),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.my_location_rounded,
                    size: 22, color: kBlack),
              ),
            ),
          ),
        ],
      );
    });
  }

  // ── LOCATION BUBBLE ───────────────────────────────────────────────────────

  Widget _locationBubble({
    required String tag,
    required String name,
    required Color tagColor,
    required IconData icon,
  }) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 175),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tagColor.withOpacity(0.35), width: 1),
        boxShadow: [
          BoxShadow(
            color: kBlack.withOpacity(0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11, color: tagColor),
              const SizedBox(width: 4),
              Text(tag,
                  style: kInter(
                      size: 9.5, weight: FontWeight.w700, color: tagColor)),
            ],
          ),
          const SizedBox(height: 3),
          Text(name,
              style: kPoppins(size: 11, weight: FontWeight.w600),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  // ── INFO CHIP ─────────────────────────────────────────────────────────────

  Widget _infoChip({
    required IconData icon,
    required String primary,
    required String secondary,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: kBlack.withOpacity(0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: kGrey),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(primary, style: kPoppins(size: 14, weight: FontWeight.bold)),
              Text(secondary, style: kInter(size: 11, color: kGrey)),
            ],
          ),
        ],
      ),
    );
  }

  // ── DRIVER MARKER ─────────────────────────────────────────────────────────

  Widget _driverMarker() {
    final tag = widget.driverName.isNotEmpty
        ? widget.driverName.split(' ').first.toUpperCase()
        : 'YOU';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: kYellow,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: kYellow.withOpacity(0.4),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Text(tag,
              style: kInter(size: 11, weight: FontWeight.bold, color: kBlack)),
        ),
        CustomPaint(
          painter: _TrianglePainter(color: kYellow),
          size: const Size(12, 7),
        ),
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: kYellow,
            shape: BoxShape.circle,
            border: Border.all(color: kWhite, width: 2.5),
            boxShadow: [
              BoxShadow(color: kYellow.withOpacity(0.5), blurRadius: 8),
            ],
          ),
        ),
      ],
    );
  }

  // ── TRIP SUMMARY BOTTOM SHEET ─────────────────────────────────────────────

  Widget _buildTripSheet() {
    return Container(
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: kBlack.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(kHPad, 14, kHPad, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: kBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Passenger + fare row
          Row(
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
                    errorBuilder: (_, __, ___) => const Icon(
                        Icons.person_rounded,
                        size: 22,
                        color: kGrey),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.passengerName,
                      style: kPoppins(size: 14, weight: FontWeight.bold)),
                  Text('Passenger', style: kInter(size: 12, color: kGrey)),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('₱ ${widget.fareAmount.toStringAsFixed(1)}',
                      style: kPoppins(
                          size: 20, weight: FontWeight.w800, color: kYellow)),
                  Text('Est. Fare', style: kInter(size: 11, color: kGrey)),
                ],
              ),
            ],
          ),

          const SizedBox(height: 12),
          Divider(color: kBorder, thickness: 1),
          const SizedBox(height: 10),

          // Route: pickup → destination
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
                        size: 14, color: kGreen),
                    SizedBox(
                      width: 2,
                      height: 18,
                      child: CustomPaint(painter: _DashedDivider()),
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
                    Text(widget.pickup,
                        style: kPoppins(size: 13, weight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text('${widget.distanceKm.toStringAsFixed(2)} km',
                        style: kInter(size: 11, color: kGrey)),
                    const SizedBox(height: 10),
                    Text(widget.destination,
                        style: kPoppins(size: 13, weight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Action buttons
          Row(
            children: [
              // Message
              Expanded(
                child: TapScale(
                  onTap: () => HapticFeedback.lightImpact(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      color: kLightGrey,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kBorder, width: 1),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.chat_bubble_outline_rounded,
                            size: 17, color: kBlack),
                        const SizedBox(width: 6),
                        Text('Message',
                            style: kInter(size: 13, weight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // ── UPDATED: Complete Trip now writes notification first ──────
              Expanded(
                flex: 2,
                child: TapScale(
                  onTap: _isCompletingTrip
                      ? () {}
                      : () {
                          _completeTrip();
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      color: _isCompletingTrip
                          ? kYellow.withOpacity(0.6)
                          : kYellow,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: kYellow.withOpacity(0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isCompletingTrip)
                          const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: kBlack,
                            ),
                          )
                        else
                          const Icon(Icons.check_circle_outline_rounded,
                              size: 17, color: kBlack),
                        const SizedBox(width: 6),
                        Text(
                          _isCompletingTrip ? 'Finishing...' : 'Complete Trip',
                          style: kInter(
                              size: 13, weight: FontWeight.bold, color: kBlack),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
