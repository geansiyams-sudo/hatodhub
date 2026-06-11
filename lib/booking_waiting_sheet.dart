import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';
import 'bookride_pass.dart'; // ← AppColors lives here

// ─────────────────────────────────────────────────────────────────────────────
// BOOKING SERVICE — cancel only (create is in main file)
// ─────────────────────────────────────────────────────────────────────────────

class _BookingSheetService {
  static Future<void> cancelBooking(String bookingId) async {
    await FirebaseFirestore.instance
        .collection('bookings')
        .doc(bookingId)
        .update({
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
    });
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// BOOKING WAITING SHEET
// ═════════════════════════════════════════════════════════════════════════════

class BookingWaitingSheet extends StatefulWidget {
  final String bookingId;

  const BookingWaitingSheet({super.key, required this.bookingId});

  /// Call this to open the sheet.
  static Future<void> show(BuildContext context, String bookingId) {
    return showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BookingWaitingSheet(bookingId: bookingId),
    );
  }

  @override
  State<BookingWaitingSheet> createState() => _BookingWaitingSheetState();
}

class _BookingWaitingSheetState extends State<BookingWaitingSheet>
    with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _rotateCtrl;
  late Animation<double> _pulseAnim;

  Timer? _autoCancelTimer;
  Timer? _countdownTimer;
  int _secondsRemaining = 120; // 2 minutes
  bool _navigating = false;

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.90, end: 1.0)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _rotateCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat();

    _autoCancelTimer = Timer(const Duration(minutes: 2), _autoCancel);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_secondsRemaining > 0) _secondsRemaining--;
      });
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _rotateCtrl.dispose();
    _autoCancelTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  // ── Auto cancel — just close the sheet, go back ────────────────────────────

  Future<void> _autoCancel() async {
    if (!mounted || _navigating) return;
    _navigating = true;
    _autoCancelTimer?.cancel();
    _countdownTimer?.cancel();
    await _BookingSheetService.cancelBooking(widget.bookingId);
    if (!mounted) return;
    // Pop the sheet — returns user to BookRidePassPage
    Navigator.of(context, rootNavigator: true).pop();
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String get _countdownText {
    final m = _secondsRemaining ~/ 60;
    final s = _secondsRemaining % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  double get _timerProgress => _secondsRemaining / 120;

  bool get _isUrgent => _secondsRemaining <= 20;

  // ── BUILD ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return PopScope(
      canPop: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(24, 0, 24, bottomPadding + 24),
        child: StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('bookings')
              .doc(widget.bookingId)
              .snapshots(),
          builder: (context, snapshot) {
            // ── Loading ──────────────────────────────────────────────────
            if (!snapshot.hasData) {
              return const SizedBox(
                height: 180,
                child: Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFFFEBA17),
                    strokeWidth: 2.5,
                  ),
                ),
              );
            }

            final data = snapshot.data!.data() as Map<String, dynamic>? ?? {};
            final status = (data['status'] ?? 'pending') as String;

            // ── Driver accepted ──────────────────────────────────────────
            if (status == 'accepted' && !_navigating) {
              _navigating = true;
              _autoCancelTimer?.cancel();
              _countdownTimer?.cancel();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                Navigator.of(context, rootNavigator: true).pop();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BookingAcceptedPage(
                      bookingId: widget.bookingId,
                      bookingData: data,
                    ),
                  ),
                );
              });
            }

            // ── Cancelled externally ─────────────────────────────────────
            if (status == 'cancelled' && !_navigating) {
              _navigating = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                Navigator.of(context, rootNavigator: true).pop();
              });
            }

            // ── Sheet content ────────────────────────────────────────────
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                const SizedBox(height: 12),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0E0E0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 28),

                // Pulsing icon
                ScaleTransition(
                  scale: _pulseAnim,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEBA17),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFEBA17).withOpacity(0.30),
                          blurRadius: 20,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.electric_rickshaw_rounded,
                      size: 34,
                      color: Color(0xFF272727),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Title
                Text(
                  'Looking for a driver',
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF272727),
                  ),
                ),

                const SizedBox(height: 6),

                Text(
                  'Your request has been sent to nearby drivers',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: const Color(0xFF9E9E9E),
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 28),

                // Circular countdown
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Track
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: CircularProgressIndicator(
                          value: 1.0,
                          strokeWidth: 6,
                          color: const Color(0xFFF5F5F5),
                        ),
                      ),
                      // Progress
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: CircularProgressIndicator(
                          value: _timerProgress,
                          strokeWidth: 6,
                          strokeCap: StrokeCap.round,
                          color: _isUrgent
                              ? Colors.redAccent
                              : const Color(0xFFFEBA17),
                        ),
                      ),
                      // Timer text
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _countdownText,
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: _isUrgent
                                  ? Colors.redAccent
                                  : const Color(0xFF272727),
                            ),
                          ),
                          Text(
                            'left',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: const Color(0xFF9E9E9E),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Spinning status row
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    RotationTransition(
                      turns: _rotateCtrl,
                      child: const Icon(
                        Icons.sync_rounded,
                        size: 14,
                        color: Color(0xFF9E9E9E),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'Waiting for driver to accept…',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: const Color(0xFF9E9E9E),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Trip summary — minimal
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F5F5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _tripRow(
                        icon: Icons.gps_fixed_rounded,
                        text: (data['originName'] ?? '').toString(),
                      ),
                      if ((data['originName'] ?? '').toString().isNotEmpty &&
                          (data['destName'] ?? '').toString().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Container(
                            width: 2,
                            height: 10,
                            color: const Color(0xFFE0E0E0),
                            margin: const EdgeInsets.symmetric(vertical: 3),
                          ),
                        ),
                      _tripRow(
                        icon: Icons.location_on_rounded,
                        text: (data['destName'] ?? '').toString(),
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1, color: Color(0xFFE8E8E8)),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(children: [
                            const Icon(Icons.people_rounded,
                                size: 14, color: Color(0xFF9E9E9E)),
                            const SizedBox(width: 6),
                            Text(
                              '${data['passengers'] ?? 1} passenger(s)',
                              style: GoogleFonts.inter(
                                  fontSize: 12, color: const Color(0xFF9E9E9E)),
                            ),
                          ]),
                          Text(
                            '₱${(data['totalFare'] as num?)?.toStringAsFixed(0) ?? '0'}',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF272727),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tripRow({required IconData icon, required String text}) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        Icon(icon, size: 13, color: const Color(0xFFFEBA17)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.inter(
              fontSize: 12,
              color: const Color(0xFF272727),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// BOOKING ACCEPTED PAGE
// ═════════════════════════════════════════════════════════════════════════════

class BookingAcceptedPage extends StatelessWidget {
  final String bookingId;
  final Map<String, dynamic> bookingData;

  const BookingAcceptedPage({
    super.key,
    required this.bookingId,
    required this.bookingData,
  });

  @override
  Widget build(BuildContext context) {
    final driverName = (bookingData['driverName'] ?? 'A driver').toString();
    final totalFare =
        (bookingData['totalFare'] as num?)?.toStringAsFixed(0) ?? '0';

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: MediaQuery.of(context).size.height -
                    MediaQuery.of(context).padding.top -
                    MediaQuery.of(context).padding.bottom,
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const Spacer(),

                    // Green check
                    Container(
                      width: 110,
                      height: 110,
                      decoration: const BoxDecoration(
                          color: Color(0xFF4CAF50), shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded,
                          color: Colors.white, size: 58),
                    ),

                    const SizedBox(height: 28),

                    Text(
                      'Driver Accepted!',
                      style: GoogleFonts.poppins(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppColors.black),
                    ),

                    const SizedBox(height: 10),

                    Text(
                      '$driverName is on the way to pick you up.',
                      style: GoogleFonts.inter(
                          fontSize: 14, color: AppColors.greyText, height: 1.6),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 32),

                    // Fare chip
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                          color: AppColors.black,
                          borderRadius: BorderRadius.circular(16)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total Fare',
                              style: GoogleFonts.inter(
                                  color: Colors.white70, fontSize: 14)),
                          Text('₱$totalFare',
                              style: GoogleFonts.poppins(
                                  color: AppColors.yellow,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),

                    // Driver info
                    if (bookingData['driverName'] != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.lightGrey,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              color: AppColors.yellow,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.person_rounded,
                                color: AppColors.black, size: 26),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(driverName,
                                    style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.black)),
                                if (bookingData['driverPhone'] != null)
                                  Text(bookingData['driverPhone'].toString(),
                                      style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: AppColors.greyText)),
                              ],
                            ),
                          ),
                          const Icon(Icons.electric_rickshaw_rounded,
                              color: AppColors.yellow, size: 28),
                        ]),
                      ),
                    ],

                    const Spacer(),

                    // Back to home
                    GestureDetector(
                      onTap: () =>
                          Navigator.popUntil(context, (r) => r.isFirst),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        decoration: BoxDecoration(
                            color: AppColors.black,
                            borderRadius: BorderRadius.circular(18)),
                        child: Center(
                          child: Text('Back to Home',
                              style: GoogleFonts.poppins(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.white)),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
