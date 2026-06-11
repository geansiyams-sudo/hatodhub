// hatodhub/lib/screens/driver/incoming_req_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// Incoming ride request overlay shown over the map.
// No bottom nav — this is a modal-style push screen.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'ride_req_driver.dart';

// ─── Dashed Line Painter ───────────────────────────────────────────────────

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kYellow
      ..strokeWidth = 2;
    double y = 0;
    while (y < size.height) {
      canvas.drawLine(Offset(0, y), Offset(0, y + 5), paint);
      y += 9;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// INCOMING REQUEST DRIVER PAGE
// ─────────────────────────────────────────────────────────────────────────────

class IncomingReqDriverPage extends StatefulWidget {
  const IncomingReqDriverPage({super.key});

  @override
  State<IncomingReqDriverPage> createState() => _IncomingReqDriverPageState();
}

class _IncomingReqDriverPageState extends State<IncomingReqDriverPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Map background
          Positioned.fill(
            child: Image.asset(
              'assets/gmaps_sample_bg.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  Container(color: const Color(0xFFDEEDD6)),
            ),
          ),

          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(onBack: () => Navigator.maybePop(context)),
                const Spacer(),
                FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: _RequestCard(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── TOP BAR ────────────────────────────────────────────────────────────

  Widget _TopBar({required VoidCallback onBack}) {
    return Container(
      color: kWhite,
      padding: const EdgeInsets.fromLTRB(kHPad, 12, kHPad, 12),
      child: Row(
        children: [
          TapScale(
            onTap: onBack,
            child:
                const Icon(Icons.arrow_back_rounded, size: 22, color: kBlack),
          ),
          const SizedBox(width: 12),
          Text('Ride Request',
              style: kPoppins(size: 18, weight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ── REQUEST CARD ───────────────────────────────────────────────────────

  Widget _RequestCard(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 24,
            offset: Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Estimated fare
          Text('ESTIMATED FARE',
              style: kInter(
                size: 11,
                weight: FontWeight.w600,
                color: kGrey,
              )),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text('₱ ', style: kPoppins(size: 28, weight: FontWeight.bold)),
              Text('65.00', style: kPoppins(size: 40, weight: FontWeight.bold)),
            ],
          ),

          const SizedBox(height: 22),

          // Route row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icons column
              Column(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      color: kYellow,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: kWhite,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 2,
                    height: 48,
                    child: CustomPaint(painter: _DashedLinePainter()),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: kWhite,
                      shape: BoxShape.circle,
                      border: Border.all(color: kGrey, width: 1.5),
                    ),
                    child: const Icon(Icons.location_on_rounded,
                        size: 16, color: kGrey),
                  ),
                ],
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PICKUP LOCATION',
                        style: kInter(
                            size: 10, weight: FontWeight.w600, color: kGrey)),
                    const SizedBox(height: 3),
                    Text('Davao del Norte State College',
                        style: kPoppins(size: 16, weight: FontWeight.bold)),
                    Text('Brgy. New Visayas, Panabo City',
                        style: kInter(size: 12, color: kGrey)),
                    const SizedBox(height: 20),
                    Text('DROP-OFF DESTINATION',
                        style: kInter(
                            size: 10, weight: FontWeight.w600, color: kGrey)),
                    const SizedBox(height: 3),
                    Text('Gaisano Grand Mall',
                        style: kPoppins(size: 16, weight: FontWeight.bold)),
                    Text('Brgy. Sto. Niño, Panabo City',
                        style: kInter(size: 12, color: kGrey)),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          Divider(color: kBorder, thickness: 1),
          const SizedBox(height: 18),

          // Distance + Passengers
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: kYellow,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.access_time_rounded,
                          color: kWhite, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('1.98 km',
                            style: kPoppins(size: 22, weight: FontWeight.bold)),
                        Text('DISTANCE',
                            style: kInter(
                                size: 11,
                                weight: FontWeight.w500,
                                color: kGrey)),
                      ],
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 48, color: kBorder),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: kYellow.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.accessible_forward_rounded,
                          color: kYellow, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('2',
                            style: kPoppins(size: 22, weight: FontWeight.bold)),
                        Text('NO. OF PASSENGER',
                            style: kInter(
                                size: 11,
                                weight: FontWeight.w500,
                                color: kGrey)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Accept button
          TapScale(
            onTap: () {
              HapticFeedback.mediumImpact();
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 17),
              decoration: BoxDecoration(
                color: kBlack,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: kWhite, size: 20),
                  const SizedBox(width: 10),
                  Text('Accept Ride',
                      style: kPoppins(
                          size: 15, weight: FontWeight.bold, color: kWhite)),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Decline button
          TapScale(
            onTap: () {
              HapticFeedback.mediumImpact();
              Navigator.pushReplacement(
                context,
                smoothRoute(const RideReqDriverPage()),
              );
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 17),
              decoration: BoxDecoration(
                color: const Color(0xFFDDDDDD),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: Text('Decline',
                    style: kPoppins(
                        size: 15, weight: FontWeight.bold, color: kBlack)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
