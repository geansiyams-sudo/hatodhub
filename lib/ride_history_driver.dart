// hatodhub/lib/screens/driver/ride_history_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// Driver Ride History screen — real Firestore data
// Nav index: 3
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_driver.dart';
import 'earnings_driver.dart';
import 'personal_info_driver.dart';
import 'drivers_rating.dart';

// ─── Data model ───────────────────────────────────────────────────────────

class _RideRecord {
  final String passengerName;
  final String date;
  final String pickup;
  final String destination;
  final double fare;
  final String? avatarAsset;
  final DateTime rawDate;

  const _RideRecord({
    required this.passengerName,
    required this.date,
    required this.pickup,
    required this.destination,
    required this.fare,
    required this.rawDate,
  });
}

// ─── Helpers ──────────────────────────────────────────────────────────────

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

// ─── Page ─────────────────────────────────────────────────────────────────

class RideHistoryDriverPage extends StatefulWidget {
  final String userName;
  const RideHistoryDriverPage({super.key, required this.userName});

  @override
  State<RideHistoryDriverPage> createState() => _RideHistoryDriverPageState();
}

class _RideHistoryDriverPageState extends State<RideHistoryDriverPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 3;

  // ── Firestore state ──
  bool _loading = true;
  double _totalCash = 0;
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

  // ── Data fetching ────────────────────────────────────────────────────────

  Future<void> _loadRides() async {
    setState(() => _loading = true);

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

      final snapshot = await FirebaseFirestore.instance
          .collection('bookings')
          .where('driverId', isEqualTo: uid)
          .where('status', whereIn: ['completed', 'accepted'])
          .orderBy('createdAt', descending: true)
          .get();

      double totalCash = 0;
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
        totalCash += fare;
        totalTrips++;

        // Passenger name — try passengerName field, fallback to 'Passenger'
        final String passengerName =
            (data['passengerName'] ?? data['userName'] ?? 'Passenger')
                .toString();

        // Shorten location strings
        String _shorten(String s) =>
            s.contains(',') ? s.split(',').first.trim() : s;

        final String pickup =
            _shorten((data['originName'] ?? data['origin'] ?? '').toString());
        final String destination = _shorten(
            (data['destName'] ?? data['destination'] ?? '').toString());

        rides.add(_RideRecord(
          passengerName: passengerName,
          date: _formatDate(rideDate),
          pickup: pickup.isNotEmpty ? pickup : 'Unknown pickup',
          destination:
              destination.isNotEmpty ? destination : 'Unknown destination',
          fare: fare,
          rawDate: rideDate,
        ));
      }

      setState(() {
        _totalCash = totalCash;
        _totalTrips = totalTrips;
        _avgFare = totalTrips > 0 ? totalCash / totalTrips : 0;
        _rides = rides;
        _loading = false;
      });

      _fadeCtrl.forward(from: 0);
    } catch (e) {
      debugPrint('RideHistoryDriverPage error: $e');
      setState(() => _loading = false);
    }
  }

  // ── Month navigation ─────────────────────────────────────────────────────

  void _prevMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
    _loadRides();
  }

  void _nextMonth() {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    if (next.isAfter(DateTime(now.year, now.month)))
      return; // can't go to future
    setState(() => _selectedMonth = next);
    _loadRides();
  }

  bool get _canGoNext {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    return !next.isAfter(DateTime(now.year, now.month));
  }

  // ── Navigation ───────────────────────────────────────────────────────────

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
        break;
      case 4:
        Navigator.pushReplacement(context,
            navRoute(PersonalInfoDriverPage(userName: widget.userName)));
        break;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLightGrey,
      body: SafeArea(
        bottom: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: kYellow))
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
                          color: kYellow,
                          onRefresh: _loadRides,
                          child: SingleChildScrollView(
                            padding:
                                const EdgeInsets.fromLTRB(kHPad, 18, kHPad, 8),
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _SummaryCard(
                                  totalCash: _totalCash,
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
                                      child:
                                          _RideCard(ride: _rides[i], index: i),
                                    ),
                                  ),
                                const SizedBox(height: 8),
                              ],
                            ),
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
          Text('Ride History',
              style: kPoppins(size: 18, weight: FontWeight.w700)),
          const Spacer(),
          // ── Month navigator ──
          Row(
            children: [
              TapScale(
                onTap: onPrev,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: kYellow.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.chevron_left_rounded,
                      size: 20, color: kYellow),
                ),
              ),
              const SizedBox(width: 6),
              TapScale(
                onTap: onNext ?? () {},
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: onNext != null
                        ? kYellow.withOpacity(0.12)
                        : kGrey.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.chevron_right_rounded,
                      size: 20,
                      color: onNext != null ? kYellow : kGrey.withOpacity(0.3)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Summary Card ──────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  final double totalCash;
  final String month;

  const _SummaryCard({required this.totalCash, required this.month});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: kCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TOTAL CASH COLLECTED',
              style: kInter(
                  size: 10.5,
                  weight: FontWeight.w600,
                  color: kBlack.withOpacity(0.45))),
          const SizedBox(height: 6),
          Text(_fmtPeso(totalCash),
              style: kPoppins(size: 30, weight: FontWeight.w800)),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.calendar_month_outlined, size: 15, color: kGrey),
              const SizedBox(width: 6),
              Text(month,
                  style:
                      kInter(size: 12, weight: FontWeight.w500, color: kGrey)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Stats Row ─────────────────────────────────────────────────────────────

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
            label: 'Total trips',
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
      decoration: kCardDecoration(),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: kYellow),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style:
                      kInter(size: 11, weight: FontWeight.w500, color: kGrey)),
              const SizedBox(height: 2),
              Text(
                showPeso ? '₱ $value' : value,
                style: kPoppins(size: 18, weight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Recent Rides Header ───────────────────────────────────────────────────

class _RecentRidesHeader extends StatelessWidget {
  final String month;
  const _RecentRidesHeader({required this.month});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('Recent Rides',
            style: kPoppins(size: 16, weight: FontWeight.w700)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: kYellow.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(month,
              style: kInter(size: 11, weight: FontWeight.w600, color: kYellow)),
        ),
      ],
    );
  }
}

// ─── Empty State ───────────────────────────────────────────────────────────

class _EmptyRides extends StatelessWidget {
  final String month;
  const _EmptyRides({required this.month});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36),
      decoration: kCardDecoration(),
      child: Column(
        children: [
          Icon(Icons.electric_rickshaw_rounded,
              size: 48, color: kGrey.withOpacity(0.35)),
          const SizedBox(height: 10),
          Text('No rides in $month',
              style: kPoppins(
                  size: 14,
                  weight: FontWeight.w600,
                  color: kGrey.withOpacity(0.6))),
          const SizedBox(height: 4),
          Text('Your completed rides will appear here.',
              style: kInter(size: 12, color: kGrey.withOpacity(0.5))),
        ],
      ),
    );
  }
}

// ─── Ride Card ─────────────────────────────────────────────────────────────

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
          decoration: kCardDecoration(radius: kRadiusL),
          child: Column(
            children: [
              // ── Passenger row ──────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: kLightGrey,
                      border: Border.all(color: kBorder, width: 1.5),
                    ),
                    child: ClipOval(
                      child: widget.ride.avatarAsset != null
                          ? Image.asset(widget.ride.avatarAsset!,
                              fit: BoxFit.cover)
                          : const Icon(Icons.person_rounded,
                              size: 22, color: kGrey),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.ride.passengerName,
                            style:
                                kPoppins(size: 13.5, weight: FontWeight.w600)),
                        const SizedBox(height: 1),
                        Text(widget.ride.date,
                            style: kInter(size: 11, color: kGrey)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_fmtPeso(widget.ride.fare),
                          style: kPoppins(
                              size: 16,
                              weight: FontWeight.w700,
                              color: kYellow)),
                      Text('Cash Collected',
                          style: kInter(size: 10, color: kGrey)),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 14),
              Divider(height: 1, color: kBorder),
              const SizedBox(height: 12),

              // ── Location route ─────────────────────────────────────────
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
                            color: kYellow,
                            border: Border.all(color: kYellow, width: 2),
                          ),
                        ),
                        Container(
                          width: 2,
                          height: 30,
                          color: kYellow.withOpacity(0.35),
                        ),
                        const Icon(Icons.location_on_rounded,
                            size: 16, color: kGrey),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PICKUP LOCATION',
                            style: kInter(
                                size: 9.5,
                                weight: FontWeight.w600,
                                color: kBlack.withOpacity(0.4))),
                        const SizedBox(height: 2),
                        Text(widget.ride.pickup,
                            style: kInter(size: 12.5, weight: FontWeight.w500)),
                        const SizedBox(height: 14),
                        Text('DESTINATION',
                            style: kInter(
                                size: 9.5,
                                weight: FontWeight.w600,
                                color: kBlack.withOpacity(0.4))),
                        const SizedBox(height: 2),
                        Text(widget.ride.destination,
                            style: kInter(size: 12.5, weight: FontWeight.w500)),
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
