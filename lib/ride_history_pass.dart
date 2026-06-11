// hatodhub/lib/screens/passenger/ride_history_pass.dart
// ─────────────────────────────────────────────────────────────────────────────
// Passenger Ride History screen — real Firestore data
// Fetches rides where passengerId == current logged-in user
// Nav index: 3
// FIXED: Added error state, removed orderBy to avoid composite index requirement
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_pass.dart';
import 'viewrating_qr.dart';
import 'personal_info_pass.dart';
import 'rating_system.dart';
import 'ride_history_pass.dart';

// ─── Design tokens ────────────────────────────────────────────────────────────

const _kYellow = Color(0xFFFEBA17);
const _kWhite = Color(0xFFFFFFFF);
const _kBlack = Color(0xFF272727);
const _kLightGrey = Color(0xFFF5F5F5);
const _kGrey = Color(0xFF9E9E9E);
const _kBorder = Color(0xFFE3E3E3);
const _kDivider = Color(0xFFEEEEEE);
const double _kHPad = 18;
const double _kRadiusL = 16;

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

BoxDecoration _cardDecoration({double radius = 14}) => BoxDecoration(
      color: _kWhite,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: _kBorder),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );

// ─── Data model ───────────────────────────────────────────────────────────────

class _RideRecord {
  final String driverName;
  final String date;
  final String pickup;
  final String destination;
  final double fare;
  final String? avatarAsset;
  final DateTime rawDate;

  const _RideRecord({
    required this.driverName,
    required this.date,
    required this.pickup,
    required this.destination,
    required this.fare,
    required this.rawDate,
  });
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

DateTime? _toDateTime(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  return null;
}

String _formatDate(DateTime dt) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour < 12 ? 'AM' : 'PM';
  return '${months[dt.month - 1]} ${dt.day}, $hour:$minute $period';
}

String _monthLabel(DateTime dt) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];
  return '${months[dt.month - 1]} ${dt.year}';
}

String _fmtPeso(double v) =>
    '₱ ${v.toStringAsFixed(2).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}';

// ─── Page ─────────────────────────────────────────────────────────────────────

class RideHistoryPassPage extends StatefulWidget {
  final String userName;
  const RideHistoryPassPage({super.key, required this.userName});

  @override
  State<RideHistoryPassPage> createState() => _RideHistoryPassPageState();
}

class _RideHistoryPassPageState extends State<RideHistoryPassPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 3;

  // ── Firestore state ──────────────────────────────────────────────────────
  bool _loading = true;
  String? _error; // ADDED: error state
  double _totalSpent = 0;
  int _totalTrips = 0;
  double _avgFare = 0;
  List<_RideRecord> _rides = [];
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  late final AnimationController _fadeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final Animation<double> _fadeAnim =
      CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
  late final Animation<Offset> _slideAnim =
      Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
          .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    _loadRides();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  // ── Data fetching ─────────────────────────────────────────────────────────

  Future<void> _loadRides() async {
    setState(() {
      _loading = true;
      _error = null; // ADDED: reset error on reload
    });

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        setState(() => _loading = false);
        return;
      }

      // Month range
      final monthStart = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
      final monthEnd =
          DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);

      // FIXED: Removed orderBy('createdAt') to avoid needing a composite index.
      // Sorting is done in Dart instead after fetching.
      final snapshot = await FirebaseFirestore.instance
          .collection('bookings')
          .where('passengerId', isEqualTo: uid)
          .where('status', whereIn: ['completed', 'accepted']).get();

      double totalSpent = 0;
      int totalTrips = 0;
      final List<_RideRecord> rides = [];

      for (final doc in snapshot.docs) {
        final data = doc.data();

        final DateTime? rideDate =
            _toDateTime(data['acceptedAt']) ?? _toDateTime(data['createdAt']);
        if (rideDate == null) continue;

        // Filter to selected month
        if (rideDate.isBefore(monthStart) || !rideDate.isBefore(monthEnd)) {
          continue;
        }

        final double fare = (data['totalFare'] ?? 0).toDouble();
        totalSpent += fare;
        totalTrips++;

        final String driverName =
            (data['driverName'] ?? data['driver'] ?? 'Driver').toString();

        String shorten(String s) =>
            s.contains(',') ? s.split(',').first.trim() : s;

        final String pickup =
            shorten((data['originName'] ?? data['origin'] ?? '').toString());
        final String destination =
            shorten((data['destName'] ?? data['destination'] ?? '').toString());

        rides.add(_RideRecord(
          driverName: driverName,
          date: _formatDate(rideDate),
          pickup: pickup.isNotEmpty ? pickup : 'Unknown pickup',
          destination:
              destination.isNotEmpty ? destination : 'Unknown destination',
          fare: fare,
          rawDate: rideDate,
        ));
      }

      // FIXED: Sort in Dart instead of Firestore to avoid composite index
      rides.sort((a, b) => b.rawDate.compareTo(a.rawDate));

      setState(() {
        _totalSpent = totalSpent;
        _totalTrips = totalTrips;
        _avgFare = totalTrips > 0 ? totalSpent / totalTrips : 0;
        _rides = rides;
        _loading = false;
        _error = null;
      });

      _fadeCtrl.forward(from: 0);
    } catch (e) {
      debugPrint('RideHistoryPassPage error: $e');
      setState(() {
        _loading = false;
        _error = e.toString(); // ADDED: capture error message
      });
    }
  }

  // ── Month navigation ──────────────────────────────────────────────────────

  void _prevMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
    _loadRides();
  }

  void _nextMonth() {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    if (next.isAfter(DateTime(now.year, now.month))) return;
    setState(() => _selectedMonth = next);
    _loadRides();
  }

  bool get _canGoNext {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    return !next.isAfter(DateTime(now.year, now.month));
  }

  // ── Passenger bottom nav ──────────────────────────────────────────────────

  void _handleNavTap(int i) {
    if (i == _activeNav) return;
    switch (i) {
      case 0:
        Navigator.pushReplacement(
            context, smoothRoute(HomePassPage(userName: widget.userName)));
        break;
      case 1:
        Navigator.pushReplacement(
            context, smoothRoute(RatingSystemPage(userName: widget.userName)));
        break;
      case 2:
        Navigator.pushReplacement(
            context, smoothRoute(const ViewRatingQrPage()));
        break;
      case 3:
        break; // already here
      case 4:
        Navigator.pushReplacement(context,
            smoothRoute(PersonalInfoPassPage(userName: widget.userName)));
        break;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kLightGrey,
      body: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: _kYellow))
            // ADDED: error state UI
            : _error != null
                ? _ErrorView(
                    error: _error!,
                    onRetry: _loadRides,
                  )
                : FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: Column(
                        children: [
                          _TopBar(
                            onBack: () => Navigator.maybePop(context),
                            selectedMonth: _selectedMonth,
                            onPrev: _prevMonth,
                            onNext: _canGoNext ? _nextMonth : null,
                          ),
                          Expanded(
                            child: RefreshIndicator(
                              color: _kYellow,
                              onRefresh: _loadRides,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                    _kHPad, 18, _kHPad, 8),
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: BouncingScrollPhysics(),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _SummaryCard(
                                      totalSpent: _totalSpent,
                                      month: _monthLabel(_selectedMonth),
                                    ),
                                    const SizedBox(height: 14),
                                    _StatsRow(
                                      totalTrips: _totalTrips,
                                      avgFare: _avgFare,
                                    ),
                                    const SizedBox(height: 22),
                                    _RecentRidesHeader(
                                        month: _monthLabel(_selectedMonth)),
                                    const SizedBox(height: 12),
                                    if (_rides.isEmpty)
                                      _EmptyRides(
                                          month: _monthLabel(_selectedMonth))
                                    else
                                      ...List.generate(
                                        _rides.length,
                                        (i) => Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 12),
                                          child: _RideCard(
                                              ride: _rides[i], index: i),
                                        ),
                                      ),
                                    const SizedBox(height: 8),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // ── Passenger bottom nav ──────────────────────────
                          _PassBottomNavBar(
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

// ─── Error View ───────────────────────────────────────────────────────────────
// ADDED: Shows a friendly error message with a retry button

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded,
                size: 52, color: _kGrey.withOpacity(0.4)),
            const SizedBox(height: 16),
            Text(
              'Could not load ride history',
              style: _poppins(size: 15, weight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Please check your connection and try again.',
              style: _inter(size: 12, color: _kGrey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            // Show raw error in debug mode
            Text(
              error,
              style: _inter(size: 10, color: _kGrey.withOpacity(0.55)),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
                decoration: BoxDecoration(
                  color: _kYellow,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: _kYellow.withOpacity(0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  'Try Again',
                  style: _poppins(
                      size: 14, weight: FontWeight.w700, color: _kWhite),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Top Bar ──────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final VoidCallback onBack;
  final DateTime selectedMonth;
  final VoidCallback onPrev;
  final VoidCallback? onNext;

  const _TopBar({
    required this.onBack,
    required this.selectedMonth,
    required this.onPrev,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kLightGrey,
      padding: const EdgeInsets.symmetric(horizontal: _kHPad, vertical: 14),
      child: Row(
        children: [
          GestureDetector(
            onTap: onBack,
            child:
                const Icon(Icons.arrow_back_rounded, size: 22, color: _kBlack),
          ),
          const SizedBox(width: 12),
          Text('Ride History',
              style: _poppins(size: 18, weight: FontWeight.w700)),
          const Spacer(),
          // Month navigator
          Row(
            children: [
              _NavBtn(onTap: onPrev, icon: Icons.chevron_left_rounded),
              const SizedBox(width: 6),
              _NavBtn(
                onTap: onNext ?? () {},
                icon: Icons.chevron_right_rounded,
                enabled: onNext != null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NavBtn extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final bool enabled;

  const _NavBtn({
    required this.onTap,
    required this.icon,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color:
              enabled ? _kYellow.withOpacity(0.12) : _kGrey.withOpacity(0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon,
            size: 20, color: enabled ? _kYellow : _kGrey.withOpacity(0.3)),
      ),
    );
  }
}

// ─── Summary Card ─────────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  final double totalSpent;
  final String month;

  const _SummaryCard({required this.totalSpent, required this.month});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TOTAL FARE SPENT',
              style: _inter(
                  size: 10.5,
                  weight: FontWeight.w600,
                  color: _kBlack.withOpacity(0.45))),
          const SizedBox(height: 6),
          Text(_fmtPeso(totalSpent),
              style: _poppins(size: 30, weight: FontWeight.w800)),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.calendar_month_outlined,
                  size: 15, color: _kGrey),
              const SizedBox(width: 6),
              Text(month,
                  style:
                      _inter(size: 12, weight: FontWeight.w500, color: _kGrey)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Stats Row ────────────────────────────────────────────────────────────────

class _StatsRow extends StatelessWidget {
  final int totalTrips;
  final double avgFare;

  const _StatsRow({required this.totalTrips, required this.avgFare});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.electric_rickshaw_rounded,
            label: 'Total Rides',
            value: '$totalTrips',
            showPeso: false,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            icon: Icons.account_balance_wallet_outlined,
            label: 'Avg. Fare',
            value: avgFare.toStringAsFixed(0),
            showPeso: true,
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool showPeso;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.showPeso,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: _kYellow.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: _kYellow),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style:
                      _inter(size: 11, weight: FontWeight.w500, color: _kGrey)),
              const SizedBox(height: 2),
              Text(
                showPeso ? '₱ $value' : value,
                style: _poppins(size: 18, weight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Recent Rides Header ──────────────────────────────────────────────────────

class _RecentRidesHeader extends StatelessWidget {
  final String month;
  const _RecentRidesHeader({required this.month});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Recent Rides',
            style: _poppins(size: 16, weight: FontWeight.w700)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _kYellow.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(month,
              style:
                  _inter(size: 11, weight: FontWeight.w600, color: _kYellow)),
        ),
      ],
    );
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyRides extends StatelessWidget {
  final String month;
  const _EmptyRides({required this.month});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Icon(Icons.electric_rickshaw_rounded,
              size: 48, color: _kGrey.withOpacity(0.35)),
          const SizedBox(height: 10),
          Text('No rides in $month',
              style: _poppins(
                  size: 14,
                  weight: FontWeight.w600,
                  color: _kGrey.withOpacity(0.6))),
          const SizedBox(height: 4),
          Text('Your completed rides will appear here.',
              style: _inter(size: 12, color: _kGrey.withOpacity(0.5))),
        ],
      ),
    );
  }
}

// ─── Ride Card ────────────────────────────────────────────────────────────────

class _RideCard extends StatefulWidget {
  final _RideRecord ride;
  final int index;

  const _RideCard({required this.ride, required this.index});

  @override
  State<_RideCard> createState() => _RideCardState();
}

class _RideCardState extends State<_RideCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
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
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: _cardDecoration(radius: _kRadiusL),
          child: Column(
            children: [
              // ── Driver row ───────────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _kLightGrey,
                      border: Border.all(color: _kBorder, width: 1.5),
                    ),
                    child: ClipOval(
                      child: widget.ride.avatarAsset != null
                          ? Image.asset(widget.ride.avatarAsset!,
                              fit: BoxFit.cover)
                          : const Icon(Icons.person_rounded,
                              size: 22, color: _kGrey),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.ride.driverName,
                            style:
                                _poppins(size: 13.5, weight: FontWeight.w600)),
                        const SizedBox(height: 1),
                        Text(widget.ride.date,
                            style: _inter(size: 11, color: _kGrey)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_fmtPeso(widget.ride.fare),
                          style: _poppins(
                              size: 16,
                              weight: FontWeight.w700,
                              color: _kYellow)),
                      Text('Fare Paid', style: _inter(size: 10, color: _kGrey)),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 14),
              Divider(height: 1, color: _kDivider),
              const SizedBox(height: 12),

              // ── Location route ────────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 20,
                    child: Column(
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _kYellow,
                            border: Border.all(color: _kYellow, width: 2),
                          ),
                        ),
                        Container(
                          width: 2,
                          height: 30,
                          color: _kYellow.withOpacity(0.35),
                        ),
                        const Icon(Icons.location_on_rounded,
                            size: 16, color: _kGrey),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PICKUP LOCATION',
                            style: _inter(
                                size: 9.5,
                                weight: FontWeight.w600,
                                color: _kBlack.withOpacity(0.4))),
                        const SizedBox(height: 2),
                        Text(widget.ride.pickup,
                            style: _inter(size: 12.5, weight: FontWeight.w500)),
                        const SizedBox(height: 14),
                        Text('DESTINATION',
                            style: _inter(
                                size: 9.5,
                                weight: FontWeight.w600,
                                color: _kBlack.withOpacity(0.4))),
                        const SizedBox(height: 2),
                        Text(widget.ride.destination,
                            style: _inter(size: 12.5, weight: FontWeight.w500)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Passenger Bottom Nav Bar ─────────────────────────────────────────────────

class _PassBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _PassBottomNavBar({
    required this.selectedIndex,
    required this.onTap,
  });

  static const _items = [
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
    return Container(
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
        children: List.generate(_items.length, (i) {
          final item = _items[i];
          final isActive = selectedIndex == i;

          if (item.isScan) {
            return GestureDetector(
              onTap: () => onTap(i),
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

          return GestureDetector(
            onTap: () => onTap(i),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isActive ? item.activeIcon : item.icon,
                  size: 24,
                  color: isActive ? _kYellow : _kGrey,
                ),
                const SizedBox(height: 4),
                Text(
                  item.label,
                  style: isActive
                      ? _inter(
                          size: 10, weight: FontWeight.w600, color: _kYellow)
                      : _inter(
                          size: 10, weight: FontWeight.w500, color: _kGrey),
                ),
              ],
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
  final bool isScan;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.isScan = false,
  });
}
