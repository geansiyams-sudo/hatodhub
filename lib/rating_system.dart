// hatodhub/lib/screens/passenger/rating_system.dart
// ─────────────────────────────────────────────────────────────────────────────
// UPDATED: Added `preselectedDriverId` parameter.
//          When navigated from the QR scanner, the scanned driver is
//          auto-fetched and selected — no manual search needed.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'home_pass.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────

const _kYellow = Color(0xFFFEBA17);
const _kWhite = Color(0xFFFFFFFF);
const _kBlack = Color(0xFF272727);
const _kLightGrey = Color(0xFFF5F5F5);
const _kGreyText = Color(0xFF9E9E9E);
const _kDivider = Color(0xFFEEEEEE);
const _kGreen = Color(0xFF4CAF50);
const _kGreenLight = Color(0xFFE8F5E9);
const _kRed = Color(0xFFE53935);
const _kRedLight = Color(0xFFFFEBEE);
const _kOnlineGreen = Color(0xFF00C853);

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

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATED TAP WIDGET
// ─────────────────────────────────────────────────────────────────────────────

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

// ─────────────────────────────────────────────────────────────────────────────
// FEEDBACK OPTION MODEL
// ─────────────────────────────────────────────────────────────────────────────

enum _FeedbackType { positive, negative }

class _FeedbackOption {
  final String label;
  final _FeedbackType type;
  bool selected;

  _FeedbackOption({
    required this.label,
    required this.type,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// DRIVER MODEL
// ─────────────────────────────────────────────────────────────────────────────

class _DriverModel {
  final String id;
  final String name;
  final String association;
  final String tier;
  final double rating;
  final bool isOnline;
  final String? avatarUrl;

  _DriverModel({
    required this.id,
    required this.name,
    required this.association,
    required this.tier,
    required this.rating,
    required this.isOnline,
    this.avatarUrl,
  });

  factory _DriverModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return _DriverModel(
      id: doc.id,
      name: data['fullName'] ?? 'Unknown Driver',
      association: data['phone'] ?? '',
      tier: 'Driver',
      rating: (data['rating'] ?? 0.0).toDouble(),
      isOnline: data['isOnline'] ?? false,
      avatarUrl: data['avatarUrl'],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MY RATING MODEL
// ─────────────────────────────────────────────────────────────────────────────

class _MyRatingModel {
  final String driverName;
  final String? driverAvatarUrl;
  final List<Map<String, dynamic>> feedbackChips;
  final String comment;
  final DateTime? submittedAt;

  _MyRatingModel({
    required this.driverName,
    this.driverAvatarUrl,
    required this.feedbackChips,
    required this.comment,
    this.submittedAt,
  });

  factory _MyRatingModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final chips = (data['feedbackChips'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    DateTime? ts;
    if (data['submittedAt'] is Timestamp) {
      ts = (data['submittedAt'] as Timestamp).toDate();
    }
    return _MyRatingModel(
      driverName: data['driverName'] ?? 'Unknown Driver',
      driverAvatarUrl: data['driverAvatarUrl'],
      feedbackChips: chips,
      comment: data['comment'] ?? '',
      submittedAt: ts,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// RATING SYSTEM PAGE
// ─────────────────────────────────────────────────────────────────────────────

class RatingSystemPage extends StatefulWidget {
  final String userName;

  /// When set (coming from QR scanner), this driver is auto-fetched
  /// and pre-selected so the passenger can rate immediately.
  final String? preselectedDriverId;

  const RatingSystemPage({
    super.key,
    this.userName = '',
    this.preselectedDriverId, // ← NEW
  });

  @override
  State<RatingSystemPage> createState() => _RatingSystemPageState();
}

class _RatingSystemPageState extends State<RatingSystemPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _feedbackCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  // Tab state: 0 = All Drivers, 1 = My Ratings
  int _selectedTab = 0;

  // Search state
  List<_DriverModel> _searchResults = [];
  bool _isSearching = false;
  bool _showDropdown = false;

  // All drivers list
  List<_DriverModel> _allDrivers = [];
  bool _isLoadingDrivers = false;

  // My ratings list
  List<_MyRatingModel> _myRatings = [];
  bool _isLoadingMyRatings = false;
  bool _myRatingsFetched = false;

  // Selected driver
  _DriverModel? _selectedDriver;

  // ── NEW: loading state for QR preselect ──────────────────────────────────
  bool _isPreselecting = false;

  // Submit state
  bool _isSubmitting = false;

  final List<_FeedbackOption> _options = [
    _FeedbackOption(label: 'Safety', type: _FeedbackType.positive),
    _FeedbackOption(
        label: 'Vehicle Condition & Good Hygiene',
        type: _FeedbackType.positive),
    _FeedbackOption(
        label: 'Driving & Punctuality', type: _FeedbackType.positive),
    _FeedbackOption(label: 'Customer Service', type: _FeedbackType.positive),
    _FeedbackOption(
        label: 'Attitude / Using Foul Words', type: _FeedbackType.negative),
    _FeedbackOption(label: 'Rude', type: _FeedbackType.negative),
  ];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();

    _searchFocus.addListener(() {
      if (!_searchFocus.hasFocus) {
        Future.delayed(const Duration(milliseconds: 150), () {
          if (mounted) setState(() => _showDropdown = false);
        });
      }
    });

    _fetchAllDrivers();

    // ── AUTO-SELECT driver if coming from QR scanner ──────────────────────
    if (widget.preselectedDriverId != null) {
      _preselectDriver(widget.preselectedDriverId!);
    }
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _feedbackCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ── PRESELECT DRIVER (QR flow) ────────────────────────────────────────────
  // Fetches the scanned driver from Firestore and auto-selects them so the
  // passenger lands directly on the rating form — no search required.

  Future<void> _preselectDriver(String driverId) async {
    setState(() => _isPreselecting = true);
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(driverId)
          .get();

      if (!mounted) return;

      if (doc.exists) {
        final driver = _DriverModel.fromFirestore(doc);
        setState(() {
          _selectedDriver = driver;
          _searchCtrl.text = driver.name;
          _isPreselecting = false;
        });
      } else {
        // Driver doc disappeared between scan and page load (edge case)
        setState(() => _isPreselecting = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  'Could not load driver info. Please search manually.',
                  style: _inter(color: _kWhite)),
              backgroundColor: _kRed,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Preselect driver error: $e');
      if (!mounted) return;
      setState(() => _isPreselecting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not load driver info. Please search manually.',
              style: _inter(color: _kWhite)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  // ── FETCH ALL DRIVERS ─────────────────────────────────────────────────────

  Future<void> _fetchAllDrivers() async {
    setState(() => _isLoadingDrivers = true);
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('accountType', isEqualTo: 'Driver')
          .get();
      if (!mounted) return;
      setState(() {
        _allDrivers = snapshot.docs
            .map((doc) => _DriverModel.fromFirestore(doc))
            .toList();
        _isLoadingDrivers = false;
      });
    } catch (e) {
      debugPrint('Fetch drivers error: $e');
      if (!mounted) return;
      setState(() => _isLoadingDrivers = false);
    }
  }

  // ── FETCH MY RATINGS ──────────────────────────────────────────────────────

  Future<void> _fetchMyRatings() async {
    if (_myRatingsFetched) return;
    setState(() => _isLoadingMyRatings = true);
    try {
      final snapshot = await FirebaseFirestore.instance
          .collectionGroup('reviews')
          .where('passengerName', isEqualTo: widget.userName)
          .orderBy('submittedAt', descending: true)
          .get();
      if (!mounted) return;
      setState(() {
        _myRatings = snapshot.docs
            .map((doc) => _MyRatingModel.fromFirestore(doc))
            .toList();
        _isLoadingMyRatings = false;
        _myRatingsFetched = true;
      });
    } catch (e) {
      debugPrint('Fetch my ratings error: $e');
      if (!mounted) return;
      setState(() => _isLoadingMyRatings = false);
    }
  }

  // ── SEARCH LOGIC ──────────────────────────────────────────────────────────

  Future<void> _searchDrivers(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
        _showDropdown = false;
      });
      return;
    }

    setState(() => _isSearching = true);

    try {
      final queryLower = query.toLowerCase();
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('accountType', isEqualTo: 'Driver')
          .get();

      if (!mounted) return;

      final results = snapshot.docs
          .map((doc) => _DriverModel.fromFirestore(doc))
          .where((d) => d.name.toLowerCase().contains(queryLower))
          .take(8)
          .toList();

      setState(() {
        _searchResults = results;
        _isSearching = false;
        _showDropdown = results.isNotEmpty;
      });
    } catch (e) {
      debugPrint('Search error: $e');
      if (!mounted) return;
      setState(() {
        _isSearching = false;
        _showDropdown = false;
      });
    }
  }

  void _selectDriver(_DriverModel driver) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDriver = driver;
      _searchCtrl.text = driver.name;
      _searchResults = [];
      _showDropdown = false;
      for (final o in _options) {
        o.selected = false;
      }
      _feedbackCtrl.clear();
    });
    _searchFocus.unfocus();
  }

  // ── CHIP TOGGLE ───────────────────────────────────────────────────────────

  void _toggleOption(int index) {
    HapticFeedback.selectionClick();
    setState(() => _options[index].selected = !_options[index].selected);
  }

  // ── SUBMIT TO FIRESTORE ───────────────────────────────────────────────────

  Future<void> _submitRating() async {
    if (_selectedDriver == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please search and select a driver first.',
              style: _inter(color: _kWhite)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);

    try {
      final selectedChips = _options
          .where((o) => o.selected)
          .map((o) => {
                'label': o.label,
                'type':
                    o.type == _FeedbackType.positive ? 'positive' : 'negative',
              })
          .toList();

      await FirebaseFirestore.instance
          .collection('ratings')
          .doc(_selectedDriver!.id)
          .collection('reviews')
          .add({
        'driverId': _selectedDriver!.id,
        'driverName': _selectedDriver!.name,
        'passengerName': widget.userName,
        'feedbackChips': selectedChips,
        'comment': _feedbackCtrl.text.trim(),
        'submittedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => _SuccessDialog(driverName: _selectedDriver!.name),
      );

      setState(() {
        _myRatingsFetched = false;
        _myRatings = [];
        _selectedDriver = null;
        _searchCtrl.clear();
        _feedbackCtrl.clear();
        for (final o in _options) {
          o.selected = false;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to submit. Please try again.',
              style: _inter(color: _kWhite)),
          backgroundColor: _kRed,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kWhite,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Stack(
              children: [
                Column(
                  children: [
                    _topBar(context),
                    Expanded(
                      child: _isPreselecting
                          // ── Loading spinner while auto-selecting QR driver ──
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: _kYellow,
                                strokeWidth: 2.5,
                              ),
                            )
                          : SingleChildScrollView(
                              padding:
                                  const EdgeInsets.fromLTRB(20, 20, 20, 120),
                              physics: const BouncingScrollPhysics(),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // ── QR BADGE (shown when pre-selected) ────
                                  if (widget.preselectedDriverId != null &&
                                      _selectedDriver != null)
                                    _qrBadge(),

                                  // ── SEARCH BAR ────────────────────────────
                                  _searchBar(),
                                  const SizedBox(height: 16),

                                  // ── TABS ──────────────────────────────────
                                  _tabBar(),
                                  const SizedBox(height: 20),

                                  // ── TAB CONTENT ───────────────────────────
                                  if (_selectedTab == 0) ...[
                                    if (_selectedDriver != null) ...[
                                      _driverCard(_selectedDriver!),
                                      const SizedBox(height: 24),
                                      Text(
                                        "Let your driver know what you liked.",
                                        style: _poppins(
                                            size: 15, weight: FontWeight.bold),
                                      ),
                                      const SizedBox(height: 14),
                                      _feedbackChips(),
                                      const SizedBox(height: 20),
                                      Divider(color: _kDivider, thickness: 1),
                                      const SizedBox(height: 16),
                                      _othersSection(),
                                      const SizedBox(height: 100),
                                    ] else ...[
                                      _allDriversList(),
                                    ],
                                  ] else ...[
                                    _myRatingsTab(),
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ],
                ),

                // Floating Submit button (only on All Drivers tab)
                if (_selectedTab == 0)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: _bottomSection(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── QR BADGE — shown at top when driver was scanned ───────────────────────

  Widget _qrBadge() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _kGreenLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kGreen, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.qr_code_scanner_rounded, color: _kGreen, size: 16),
          const SizedBox(width: 8),
          Text(
            'Driver scanned via QR code',
            style: _inter(size: 12, weight: FontWeight.w600, color: _kGreen),
          ),
        ],
      ),
    );
  }

  // ── TOP BAR ───────────────────────────────────────────────────────────────

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          AnimatedTapWidget(
            onTap: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => HomePassPage(userName: widget.userName),
              ),
            ),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _kLightGrey,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: _kBlack),
            ),
          ),
          const SizedBox(width: 12),
          Text("Rate a Driver",
              style: _poppins(size: 18, weight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ── SEARCH BAR ────────────────────────────────────────────────────────────

  Widget _searchBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: _kLightGrey,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _searchFocus.hasFocus ? _kYellow : _kDivider,
              width: 1.8,
            ),
            boxShadow: _searchFocus.hasFocus
                ? [
                    BoxShadow(
                      color: _kYellow.withOpacity(0.15),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    )
                  ]
                : [],
          ),
          child: TextField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            style: _poppins(size: 14, weight: FontWeight.w500),
            cursorColor: _kYellow,
            onChanged: _searchDrivers,
            decoration: InputDecoration(
              hintText: 'Search driver by name…',
              hintStyle: _inter(size: 13, color: _kGreyText),
              prefixIcon: _isSearching
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _kYellow,
                        ),
                      ),
                    )
                  : const Icon(Icons.search_rounded,
                      color: _kGreyText, size: 22),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded,
                          color: _kGreyText, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          _searchResults = [];
                          _showDropdown = false;
                          _selectedDriver = null;
                        });
                      },
                    )
                  : null,
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
        ),

        // ── INLINE DROPDOWN RESULTS ──────────────────────────────────────
        if (_showDropdown && _searchResults.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: _kWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kDivider, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _searchResults.asMap().entries.map((entry) {
                  final i = entry.key;
                  final driver = entry.value;
                  final isLast = i == _searchResults.length - 1;
                  return InkWell(
                    onTap: () => _selectDriver(driver),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        border: isLast
                            ? null
                            : Border(
                                bottom: BorderSide(color: _kDivider, width: 1)),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: _kLightGrey,
                            backgroundImage: driver.avatarUrl != null
                                ? NetworkImage(driver.avatarUrl!)
                                : null,
                            child: driver.avatarUrl == null
                                ? const Icon(Icons.person,
                                    size: 18, color: _kGreyText)
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(driver.name,
                                    style: _poppins(
                                        size: 13, weight: FontWeight.w600)),
                                if (driver.association.isNotEmpty)
                                  Text(driver.association,
                                      style:
                                          _inter(size: 11, color: _kGreyText)),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded,
                                  size: 13, color: _kYellow),
                              const SizedBox(width: 3),
                              Text(driver.rating.toStringAsFixed(1),
                                  style: _inter(
                                      size: 12,
                                      weight: FontWeight.w600,
                                      color: _kGreyText)),
                            ],
                          ),
                          if (driver.isOnline) ...[
                            const SizedBox(width: 8),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: _kOnlineGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }

  // ── TAB BAR ───────────────────────────────────────────────────────────────

  Widget _tabBar() {
    return Container(
      decoration: BoxDecoration(
        color: _kLightGrey,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _tabItem(index: 0, label: 'All Drivers', icon: Icons.people_rounded),
          _tabItem(index: 1, label: 'My Ratings', icon: Icons.star_rounded),
        ],
      ),
    );
  }

  Widget _tabItem({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final isActive = _selectedTab == index;
    return Expanded(
      child: AnimatedTapWidget(
        onTap: () {
          if (_selectedTab == index) return;
          HapticFeedback.selectionClick();
          setState(() {
            _selectedTab = index;
            if (index == 1) {
              _selectedDriver = null;
              _searchCtrl.clear();
              _showDropdown = false;
              _fetchMyRatings();
            }
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? _kWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.07),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isActive ? _kYellow : _kGreyText),
              const SizedBox(width: 6),
              Text(
                label,
                style: _poppins(
                  size: 13,
                  weight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? _kBlack : _kGreyText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── ALL DRIVERS LIST ──────────────────────────────────────────────────────

  Widget _allDriversList() {
    if (_isLoadingDrivers) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(
          child: CircularProgressIndicator(color: _kYellow, strokeWidth: 2.5),
        ),
      );
    }

    if (_allDrivers.isEmpty) {
      return _emptyState(
        icon: Icons.people_outline_rounded,
        title: 'No drivers found',
        subtitle: 'There are no registered drivers yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_allDrivers.length} Driver${_allDrivers.length == 1 ? '' : 's'}',
          style: _inter(size: 12, color: _kGreyText, weight: FontWeight.w500),
        ),
        const SizedBox(height: 10),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _allDrivers.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _driverListTile(_allDrivers[i]),
        ),
      ],
    );
  }

  Widget _driverListTile(_DriverModel driver) {
    return AnimatedTapWidget(
      onTap: () => _selectDriver(driver),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kDivider, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: _kLightGrey,
                  backgroundImage: driver.avatarUrl != null
                      ? NetworkImage(driver.avatarUrl!)
                      : null,
                  child: driver.avatarUrl == null
                      ? const Icon(Icons.person, size: 24, color: _kGreyText)
                      : null,
                ),
                if (driver.isOnline)
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: _kOnlineGreen,
                        shape: BoxShape.circle,
                        border: Border.all(color: _kWhite, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(driver.name,
                      style: _poppins(size: 14, weight: FontWeight.w600)),
                  if (driver.association.isNotEmpty)
                    Text(driver.association,
                        style: _inter(size: 12, color: _kGreyText)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_rounded, size: 13, color: _kYellow),
                  const SizedBox(width: 3),
                  Text(driver.rating.toStringAsFixed(1),
                      style: _inter(
                          size: 12, weight: FontWeight.w600, color: _kBlack)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded,
                color: _kGreyText, size: 18),
          ],
        ),
      ),
    );
  }

  // ── MY RATINGS TAB ────────────────────────────────────────────────────────

  Widget _myRatingsTab() {
    if (_isLoadingMyRatings) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(
          child: CircularProgressIndicator(color: _kYellow, strokeWidth: 2.5),
        ),
      );
    }

    if (_myRatings.isEmpty) {
      return _emptyState(
        icon: Icons.star_outline_rounded,
        title: "No ratings yet",
        subtitle: "Ratings you submit will appear here.",
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_myRatings.length} Rating${_myRatings.length == 1 ? '' : 's'} submitted',
          style: _inter(size: 12, color: _kGreyText, weight: FontWeight.w500),
        ),
        const SizedBox(height: 10),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _myRatings.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, i) => _myRatingCard(_myRatings[i]),
        ),
      ],
    );
  }

  Widget _myRatingCard(_MyRatingModel r) {
    final positiveChips =
        r.feedbackChips.where((c) => c['type'] == 'positive').toList();
    final negativeChips =
        r.feedbackChips.where((c) => c['type'] == 'negative').toList();

    String formatDate(DateTime? dt) {
      if (dt == null) return '';
      return '${dt.day}/${dt.month}/${dt.year}';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kDivider, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: _kLightGrey,
                backgroundImage: r.driverAvatarUrl != null
                    ? NetworkImage(r.driverAvatarUrl!)
                    : null,
                child: r.driverAvatarUrl == null
                    ? const Icon(Icons.person, size: 20, color: _kGreyText)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.driverName,
                        style: _poppins(size: 14, weight: FontWeight.w600)),
                    if (r.submittedAt != null)
                      Text(formatDate(r.submittedAt),
                          style: _inter(size: 11, color: _kGreyText)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_rounded, size: 13, color: _kYellow),
                    SizedBox(width: 3),
                    Text('Rated',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _kBlack)),
                  ],
                ),
              ),
            ],
          ),
          if (r.feedbackChips.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...positiveChips.map(
                    (c) => _miniChip(c['label'] ?? '', _FeedbackType.positive)),
                ...negativeChips.map(
                    (c) => _miniChip(c['label'] ?? '', _FeedbackType.negative)),
              ],
            ),
          ],
          if (r.comment.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _kLightGrey,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(r.comment, style: _inter(size: 12, color: _kBlack)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniChip(String label, _FeedbackType type) {
    final isPositive = type == _FeedbackType.positive;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isPositive ? _kGreenLight : _kRedLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isPositive ? _kGreen : _kRed, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.thumb_up_rounded : Icons.thumb_down_rounded,
            size: 11,
            color: isPositive ? _kGreen : _kRed,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isPositive ? _kGreen : _kRed,
            ),
          ),
        ],
      ),
    );
  }

  // ── EMPTY STATE ───────────────────────────────────────────────────────────

  Widget _emptyState({
    IconData icon = Icons.person_search_rounded,
    String title = 'Search for a driver',
    String subtitle = "Type a driver's name above to get started.",
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: _kLightGrey,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 38, color: _kGreyText),
            ),
            const SizedBox(height: 16),
            Text(title, style: _poppins(size: 16, weight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(subtitle,
                style: _inter(size: 13, color: _kGreyText),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  // ── DRIVER CARD ───────────────────────────────────────────────────────────

  Widget _driverCard(_DriverModel driver) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: Container(
        key: ValueKey(driver.id),
        decoration: BoxDecoration(
          color: _kWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _kYellow, width: 2),
          boxShadow: [
            BoxShadow(
              color: _kYellow.withOpacity(0.18),
              blurRadius: 22,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _kYellow, width: 2.5),
                    color: _kLightGrey,
                  ),
                  child: ClipOval(
                    child: driver.avatarUrl != null
                        ? Image.network(driver.avatarUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                                Icons.person,
                                size: 36,
                                color: _kGreyText))
                        : Image.asset(
                            'assets/user_avatar.png',
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                                Icons.person,
                                size: 36,
                                color: _kGreyText),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _kYellow,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: _kYellow.withOpacity(0.4),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, color: _kWhite, size: 12),
                      const SizedBox(width: 3),
                      Text(driver.rating.toStringAsFixed(1),
                          style: _inter(
                              size: 13,
                              weight: FontWeight.w600,
                              color: _kWhite)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(driver.name,
                      style: _poppins(size: 18, weight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(driver.association,
                      style: _inter(size: 13, color: _kGreyText)),
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: driver.isOnline ? _kGreenLight : _kLightGrey,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (driver.isOnline) _PulsingDot(),
                        if (!driver.isOnline)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: _kGreyText,
                              shape: BoxShape.circle,
                            ),
                          ),
                        const SizedBox(width: 6),
                        Text(
                          driver.isOnline ? "Online" : "Offline",
                          style: _inter(
                              size: 12,
                              weight: FontWeight.w500,
                              color: driver.isOnline ? _kGreen : _kGreyText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Container(width: 1, height: 100, color: _kDivider),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.military_tech_rounded,
                      color: _kYellow, size: 28),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        size: 11, color: _kGreyText),
                    const SizedBox(width: 3),
                    Text(driver.tier,
                        style: _inter(
                            size: 11,
                            weight: FontWeight.w500,
                            color: _kGreyText),
                        textAlign: TextAlign.center),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── FEEDBACK CHIPS ────────────────────────────────────────────────────────

  Widget _feedbackChips() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: List.generate(_options.length, (i) {
        final opt = _options[i];
        final isPositive = opt.type == _FeedbackType.positive;
        final isSelected = opt.selected;

        Color bgColor, borderColor, textColor;
        if (isSelected) {
          bgColor = isPositive ? _kGreenLight : _kRedLight;
          borderColor = isPositive ? _kGreen : _kRed;
          textColor = isPositive ? _kGreen : _kRed;
        } else {
          bgColor = _kLightGrey;
          borderColor = _kDivider;
          textColor = _kGreyText;
        }

        return AnimatedTapWidget(
          onTap: () => _toggleOption(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: borderColor, width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSelected) ...[
                  Icon(
                    isPositive
                        ? Icons.thumb_up_rounded
                        : Icons.thumb_down_rounded,
                    size: 13,
                    color: textColor,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(opt.label,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    )),
              ],
            ),
          ),
        );
      }),
    );
  }

  // ── OTHERS / FEEDBACK TEXT ────────────────────────────────────────────────

  Widget _othersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Others", style: _inter(size: 14, weight: FontWeight.w600)),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: _kLightGrey,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kDivider, width: 1.5),
          ),
          child: TextField(
            controller: _feedbackCtrl,
            maxLines: 4,
            style: _inter(size: 13, weight: FontWeight.w400),
            cursorColor: _kYellow,
            decoration: InputDecoration(
              hintText: "Write your feedback here (Optional)",
              hintStyle: _inter(size: 13, color: _kGreyText),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
        ),
      ],
    );
  }

  // ── BOTTOM SECTION ────────────────────────────────────────────────────────

  Widget _bottomSection() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _kWhite.withOpacity(0.0),
            _kWhite.withOpacity(0.95),
            _kWhite,
          ],
          stops: const [0.0, 0.25, 0.5],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: AnimatedTapWidget(
              onTap: () => HapticFeedback.lightImpact(),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("Ask Pedy for assistance!",
                      style: _inter(size: 12, weight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: _kYellow,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _kYellow.withOpacity(0.45),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.chat_bubble_rounded,
                        color: _kWhite, size: 22),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          AnimatedTapWidget(
            onTap: _isSubmitting ? null : _submitRating,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18),
              decoration: BoxDecoration(
                color: _selectedDriver != null ? _kBlack : _kGreyText,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: (_selectedDriver != null ? _kBlack : _kGreyText)
                        .withOpacity(0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Center(
                child: _isSubmitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: _kWhite,
                        ),
                      )
                    : Text("Submit",
                        style: _poppins(
                            size: 15, weight: FontWeight.bold, color: _kWhite)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SUCCESS DIALOG
// ─────────────────────────────────────────────────────────────────────────────

class _SuccessDialog extends StatelessWidget {
  final String driverName;
  const _SuccessDialog({required this.driverName});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: _kGreenLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded,
                  color: _kGreen, size: 42),
            ),
            const SizedBox(height: 18),
            Text("Rating Submitted!",
                style: GoogleFonts.poppins(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              "Your feedback for $driverName has been saved. Thank you!",
              style: GoogleFonts.inter(fontSize: 13, color: _kGreyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kBlack,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text("Done",
                    style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold, color: _kWhite)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PULSING GREEN DOT
// ─────────────────────────────────────────────────────────────────────────────

class _PulsingDot extends StatefulWidget {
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
        vsync: this, duration: const Duration(milliseconds: 850))
      ..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.4, end: 1.0).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: _kOnlineGreen,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
