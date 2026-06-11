// hatodhub/lib/screens/driver/earnings_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// Driver Earnings screen — real data from Firestore
// Nav index: 1
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_driver.dart';
import 'ride_history_driver.dart';
import 'personal_info_driver.dart';
import 'voucher_driver.dart';
import 'drivers_rating.dart';

// ─── Activity model (built from a Firestore ride doc) ──────────────────────

class _RideActivity {
  final String title; // originName → destName
  final String time; // formatted acceptedAt or createdAt
  final double amount; // totalFare
  final String status; // raw status string
  final DateTime date; // for sorting

  const _RideActivity({
    required this.title,
    required this.time,
    required this.amount,
    required this.status,
    required this.date,
  });
}

// ─── Helpers ───────────────────────────────────────────────────────────────

/// Parses a Firestore value that might be a Timestamp or null into DateTime.
DateTime? _toDateTime(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  return null;
}

/// Returns a human-readable time label from a DateTime.
String _formatTime(DateTime dt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = today.subtract(const Duration(days: 1));
  final day = DateTime(dt.year, dt.month, dt.day);

  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour < 12 ? 'AM' : 'PM';
  final timeStr = '$hour:$minute $period';

  if (day == today) return timeStr;
  if (day == yesterday) return 'Yesterday';
  return '${dt.month}/${dt.day}/${dt.year}';
}

// ─── Page ──────────────────────────────────────────────────────────────────

class EarningsDriverPage extends StatefulWidget {
  final String userName;
  const EarningsDriverPage({super.key, required this.userName});

  @override
  State<EarningsDriverPage> createState() => _EarningsDriverPageState();
}

class _EarningsDriverPageState extends State<EarningsDriverPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 1;
  int _selectedDay = DateTime.now().weekday % 7; // 0=Sun … 6=Sat

  // ── Firestore state ──
  bool _loading = true;
  double _todayEarnings = 0;
  double _weekEarnings = 0;
  List<_RideActivity> _activities = [];

  late final AnimationController _fadeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final Animation<double> _fadeAnim =
      CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
  late final Animation<Offset> _slideAnim =
      Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
          .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));

  static const _days = ['S', 'M', 'T', 'W', 'TH', 'F', 'S'];

  @override
  void initState() {
    super.initState();
    _loadEarnings();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  // ── Data fetching ────────────────────────────────────────────────────────

  Future<void> _loadEarnings() async {
    setState(() => _loading = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        setState(() => _loading = false);
        return;
      }

      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      // Start of the current week (Sunday)
      final weekdayOffset = now.weekday % 7; // 0 = Sunday
      final weekStart = todayStart.subtract(Duration(days: weekdayOffset));

      // Query rides where this driver is the assigned driver
      // and status is 'completed' or 'accepted'
      final snapshot = await FirebaseFirestore.instance
          .collection('bookings')
          .where('driverId', isEqualTo: uid)
          .where('status', whereIn: ['completed', 'accepted'])
          .orderBy('createdAt', descending: true)
          .get();

      double todayTotal = 0;
      double weekTotal = 0;
      final List<_RideActivity> activities = [];

      for (final doc in snapshot.docs) {
        final data = doc.data();

        final double fare = (data['totalFare'] ?? 0).toDouble();

        // Use acceptedAt first, fall back to createdAt
        final DateTime? rideDate =
            _toDateTime(data['acceptedAt']) ?? _toDateTime(data['createdAt']);

        if (rideDate == null) continue;

        // Today earnings
        if (!rideDate.isBefore(todayStart)) {
          todayTotal += fare;
        }
        // This-week earnings
        if (!rideDate.isBefore(weekStart)) {
          weekTotal += fare;
        }

        // Build activity label: "origin → destination"
        final String origin = (data['originName'] ?? '').toString();
        final String dest = (data['destName'] ?? '').toString();
        // Shorten origin: take first comma-segment for readability
        final String shortOrigin =
            origin.contains(',') ? origin.split(',').first.trim() : origin;
        final String shortDest =
            dest.contains(',') ? dest.split(',').first.trim() : dest;

        final String title = shortOrigin.isNotEmpty && shortDest.isNotEmpty
            ? '$shortOrigin → $shortDest'
            : shortOrigin.isNotEmpty
                ? 'From $shortOrigin'
                : 'Ride';

        activities.add(_RideActivity(
          title: title,
          time: _formatTime(rideDate),
          amount: fare,
          status: (data['status'] ?? '').toString(),
          date: rideDate,
        ));
      }

      // Sort by most recent first (already ordered by Firestore, but ensure)
      activities.sort((a, b) => b.date.compareTo(a.date));

      setState(() {
        _todayEarnings = todayTotal;
        _weekEarnings = weekTotal;
        _activities = activities;
        _loading = false;
      });

      _fadeCtrl.forward();
    } catch (e) {
      debugPrint('EarningsDriverPage error: $e');
      setState(() => _loading = false);
    }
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
                      _TopBar(onBack: () => Navigator.maybePop(context)),
                      Expanded(
                        child: RefreshIndicator(
                          color: kYellow,
                          onRefresh: _loadEarnings,
                          child: SingleChildScrollView(
                            padding:
                                const EdgeInsets.fromLTRB(kHPad, 18, kHPad, 8),
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // ── Earnings summary cards ──
                                _EarningsCards(
                                  todayEarnings: _todayEarnings,
                                  weekEarnings: _weekEarnings,
                                ),
                                const SizedBox(height: 20),
                                // ── Weekly day picker ──
                                _WeeklyActivity(
                                  days: _days,
                                  selectedDay: _selectedDay,
                                  onDayTap: (i) =>
                                      setState(() => _selectedDay = i),
                                ),
                                const SizedBox(height: 22),
                                // ── Recent activity list ──
                                Text('Recent Activity',
                                    style: kPoppins(
                                        size: 16, weight: FontWeight.w700)),
                                const SizedBox(height: 12),
                                Builder(builder: (_) {
                                  // Filter activities for the selected day (0=Sun … 6=Sat)
                                  final filtered = _activities.where((a) {
                                    return a.date.weekday % 7 == _selectedDay;
                                  }).toList();

                                  if (_activities.isEmpty || filtered.isEmpty) {
                                    return _EmptyActivity(
                                        selectedDay: _selectedDay);
                                  }

                                  return Column(
                                    children: List.generate(
                                      filtered.length,
                                      (i) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: _ActivityCard(
                                            activity: filtered[i], index: i),
                                      ),
                                    ),
                                  );
                                }),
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
  const _TopBar({required this.onBack});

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
          Text('Earnings', style: kPoppins(size: 18, weight: FontWeight.w700)),
          const Spacer(),
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: kBorder, width: 1.5),
              color: kLightGrey,
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/user_avatar.png',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.person_rounded, size: 20, color: kGrey),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Earnings Cards ────────────────────────────────────────────────────────

class _EarningsCards extends StatelessWidget {
  final double todayEarnings;
  final double weekEarnings;

  const _EarningsCards({
    required this.todayEarnings,
    required this.weekEarnings,
  });

  String _fmt(double v) =>
      '₱ ${v.toStringAsFixed(2).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}';

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Today
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.18),
              borderRadius: BorderRadius.circular(kRadius),
              border: Border.all(color: kYellow.withOpacity(0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Today',
                    style: kInter(
                        size: 12,
                        weight: FontWeight.w500,
                        color: kBlack.withOpacity(0.55))),
                const SizedBox(height: 6),
                Text(_fmt(todayEarnings),
                    style: kPoppins(size: 20, weight: FontWeight.w800)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        // This Week
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: kCardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('This Week',
                    style: kInter(
                        size: 12,
                        weight: FontWeight.w500,
                        color: kBlack.withOpacity(0.45))),
                const SizedBox(height: 6),
                Text(_fmt(weekEarnings),
                    style: kPoppins(
                        size: 20,
                        weight: FontWeight.w700,
                        color: kBlack.withOpacity(0.75))),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Weekly Activity ───────────────────────────────────────────────────────

class _WeeklyActivity extends StatelessWidget {
  final List<String> days;
  final int selectedDay;
  final ValueChanged<int> onDayTap;

  const _WeeklyActivity({
    required this.days,
    required this.selectedDay,
    required this.onDayTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: kCardDecoration(),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Weekly Activities',
                  style: kInter(size: 13, weight: FontWeight.w600)),
              TapScale(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const VoucherDriverPage()),
                ),
                child: Text('View Rewards',
                    style: kInter(
                        size: 12, weight: FontWeight.w600, color: kYellow)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(days.length, (i) {
              final isActive = selectedDay == i;
              return TapScale(
                onTap: () => onDayTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isActive ? kYellow : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    days[i],
                    style: kInter(
                      size: 12,
                      weight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color: isActive ? kWhite : kGrey,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

// ─── Empty State ───────────────────────────────────────────────────────────

class _EmptyActivity extends StatelessWidget {
  final int? selectedDay; // nullable — null means no rides at all

  const _EmptyActivity({this.selectedDay});

  static const _dayNames = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday'
  ];

  @override
  Widget build(BuildContext context) {
    final dayName = selectedDay != null ? _dayNames[selectedDay!] : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32),
      decoration: kCardDecoration(),
      child: Column(
        children: [
          Icon(Icons.receipt_long_rounded,
              size: 48, color: kGrey.withOpacity(0.4)),
          const SizedBox(height: 10),
          Text(
            dayName != null ? 'No rides on $dayName' : 'No rides yet',
            style: kPoppins(
                size: 14,
                weight: FontWeight.w600,
                color: kGrey.withOpacity(0.6)),
          ),
          const SizedBox(height: 4),
          Text(
            dayName != null
                ? 'You had no activity on $dayName this week.'
                : 'Your completed rides will appear here.',
            style: kInter(size: 12, color: kGrey.withOpacity(0.5)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
// ─── Activity Card ─────────────────────────────────────────────────────────

class _ActivityCard extends StatefulWidget {
  final _RideActivity activity;
  final int index;

  const _ActivityCard({required this.activity, required this.index});

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard>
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
    Future.delayed(Duration(milliseconds: 70 * widget.index), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// Icon and colour based on ride status
  (IconData, Color) get _iconConfig {
    switch (widget.activity.status) {
      case 'completed':
        return (Icons.electric_rickshaw_rounded, kYellow);
      case 'accepted':
        return (Icons.electric_rickshaw_rounded, kBlue);
      default:
        return (Icons.electric_rickshaw_rounded, kGrey);
    }
  }

  /// Status label shown below the title
  String get _statusLabel {
    switch (widget.activity.status) {
      case 'completed':
        return 'Completed';
      case 'accepted':
        return 'Accepted';
      default:
        return widget.activity.status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final (icon, iconColor) = _iconConfig;
    // Format amount as Philippine peso
    final amountStr =
        '+₱${widget.activity.amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')}';

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: kCardDecoration(),
          child: Row(
            children: [
              // Icon
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 22, color: iconColor),
              ),
              const SizedBox(width: 12),
              // Title + meta
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.activity.title,
                      style: kPoppins(size: 13.5, weight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(widget.activity.time,
                            style: kInter(size: 11, color: kGrey)),
                        Text(' • $_statusLabel',
                            style: kInter(size: 11, color: kGrey)),
                      ],
                    ),
                  ],
                ),
              ),
              // Amount
              Text(
                amountStr,
                style:
                    kPoppins(size: 14, weight: FontWeight.w700, color: kGreen),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
