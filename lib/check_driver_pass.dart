// hatodhub/lib/screens/driver/check_driver_pass.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math' show cos, sqrt, asin, sin;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:http/http.dart' as http;
import 'package:hatodhub/utils/app_theme.dart';

// ─── Constants ──────────────────────────────────────────────────────────────

const double _kNearbyRadiusKm = 2.0;
const double _kBaseFare = 17.0; // first _kBaseKm
const double _kBaseKm = 3.0;
const double _kExtraSlotFare = 5.0; // per extra passenger (2nd+)
const double _kBookingFee = 10.0;

// ─── Simple LatLng ──────────────────────────────────────────────────────────

class _LatLng {
  final double lat;
  final double lng;
  const _LatLng(this.lat, this.lng);
  factory _LatLng.fromPosition(Position p) => _LatLng(p.latitude, p.longitude);
}

// ─── Photon suggestion model ─────────────────────────────────────────────────

class _PlaceSuggestion {
  final String label;
  final double lat;
  final double lng;

  const _PlaceSuggestion({
    required this.label,
    required this.lat,
    required this.lng,
  });

  static List<_PlaceSuggestion> fromPhoton(Map<String, dynamic> json) {
    final features = json['features'] as List<dynamic>? ?? [];
    return features.map((f) {
      final props = f['properties'] as Map<String, dynamic>? ?? {};
      final coords =
          (f['geometry']?['coordinates'] as List<dynamic>?) ?? [0, 0];
      final parts = <String>[
        if (props['name'] != null) props['name'].toString(),
        if (props['street'] != null) props['street'].toString(),
        if (props['city'] != null) props['city'].toString(),
        if (props['state'] != null) props['state'].toString(),
      ].where((s) => s.isNotEmpty).toList();
      return _PlaceSuggestion(
        label: parts.isNotEmpty ? parts.join(', ') : 'Unknown place',
        lat: (coords[1] as num).toDouble(),
        lng: (coords[0] as num).toDouble(),
      );
    }).toList();
  }
}

// ─── NearbyDriver model ──────────────────────────────────────────────────────

class NearbyDriver {
  final String uid;
  final String name;
  final double lat;
  final double lng;
  final bool isOnline;
  final double rating;

  const NearbyDriver({
    required this.uid,
    required this.name,
    required this.lat,
    required this.lng,
    required this.isOnline,
    required this.rating,
  });

  factory NearbyDriver.fromFirestore(String id, Map<String, dynamic> data) =>
      NearbyDriver(
        uid: id,
        name: data['fullName'] as String? ?? 'Driver',
        lat: (data['latitude'] as num?)?.toDouble() ?? 0.0,
        lng: (data['longitude'] as num?)?.toDouble() ?? 0.0,
        isOnline: data['isOnline'] as bool? ?? false,
        rating: (data['rating'] as num?)?.toDouble() ?? 0.0,
      );
}

// ─── Haversine ───────────────────────────────────────────────────────────────

double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  final dLat = _deg2rad(lat2 - lat1);
  final dLon = _deg2rad(lon2 - lon1);
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(_deg2rad(lat1)) * cos(_deg2rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
  return r * 2 * asin(sqrt(a));
}

double _deg2rad(double deg) => deg * (3.141592653589793 / 180);

// ─── TapScale ────────────────────────────────────────────────────────────────

class _TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _TapScale({required this.child, required this.onTap});

  @override
  State<_TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<_TapScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
    lowerBound: 0.0,
    upperBound: 0.05,
  );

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
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) =>
            Transform.scale(scale: 1.0 - _ctrl.value, child: child),
        child: widget.child,
      ),
    );
  }
}

// ─── Page ────────────────────────────────────────────────────────────────────

class CheckDriverPassPage extends StatefulWidget {
  final double passengerLat;
  final double passengerLng;
  final String? assignedDriverUid;

  const CheckDriverPassPage({
    super.key,
    this.passengerLat = 7.3047,
    this.passengerLng = 125.6838,
    this.assignedDriverUid,
  });

  factory CheckDriverPassPage.fromPosition({
    Key? key,
    required Position position,
    String? assignedDriverUid,
  }) =>
      CheckDriverPassPage(
        key: key,
        passengerLat: position.latitude,
        passengerLng: position.longitude,
        assignedDriverUid: assignedDriverUid,
      );

  @override
  State<CheckDriverPassPage> createState() => _CheckDriverPassPageState();
}

class _CheckDriverPassPageState extends State<CheckDriverPassPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));
  late final Animation<double> _fadeAnim =
      CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);

  List<NearbyDriver> _nearbyDrivers = [];
  bool _loading = true;

  _LatLng get _passengerLoc =>
      _LatLng(widget.passengerLat, widget.passengerLng);

  @override
  void initState() {
    super.initState();
    _fadeCtrl.forward();
    _listenNearbyDrivers();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _listenNearbyDrivers() {
    FirebaseFirestore.instance
        .collection('users')
        .where('accountType', isEqualTo: 'Driver')
        .where('isOnline', isEqualTo: true)
        .snapshots()
        .listen((snap) {
      final nearby = snap.docs
          .map((d) => NearbyDriver.fromFirestore(d.id, d.data()))
          .where((drv) =>
              _haversineKm(
                  _passengerLoc.lat, _passengerLoc.lng, drv.lat, drv.lng) <=
              _kNearbyRadiusKm)
          .toList()
        ..sort((a, b) {
          if (a.uid == widget.assignedDriverUid) return -1;
          if (b.uid == widget.assignedDriverUid) return 1;
          return _haversineKm(
                  _passengerLoc.lat, _passengerLoc.lng, a.lat, a.lng)
              .compareTo(_haversineKm(
                  _passengerLoc.lat, _passengerLoc.lng, b.lat, b.lng));
        });

      if (mounted)
        setState(() {
          _nearbyDrivers = nearby;
          _loading = false;
        });
    });
  }

  void _openRideRequestSheet({NearbyDriver? preselectedDriver}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RideRequestSheet(
        passengerLat: widget.passengerLat,
        passengerLng: widget.passengerLng,
        nearbyDrivers: _nearbyDrivers,
        preselectedDriver: preselectedDriver,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLightGrey,
      // ── NO floatingActionButton ──
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Column(
          children: [
            SafeArea(
              bottom: false,
              child: _TopBar(onBack: () => Navigator.maybePop(context)),
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: kHPad, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Nearby Pedicabs',
                            style: kPoppins(size: 20, weight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          'Online drivers within ${_kNearbyRadiusKm.toStringAsFixed(0)} km of you',
                          style: kInter(size: 12, color: kGrey),
                        ),
                      ],
                    ),
                  ),
                  _NearbyBadge(count: _nearbyDrivers.length),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _nearbyDrivers.isEmpty
                      ? const _EmptyState()
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(kHPad, 0, kHPad,
                              16 + MediaQuery.of(context).padding.bottom),
                          itemCount: _nearbyDrivers.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final drv = _nearbyDrivers[index];
                            final distKm = _haversineKm(_passengerLoc.lat,
                                _passengerLoc.lng, drv.lat, drv.lng);
                            return _DriverCard(
                              driver: drv,
                              isAssigned: drv.uid == widget.assignedDriverUid,
                              distKm: distKm,
                              onRequestTap: () =>
                                  _openRideRequestSheet(preselectedDriver: drv),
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

// ─── Ride Request Bottom Sheet ────────────────────────────────────────────────

class _RideRequestSheet extends StatefulWidget {
  final double passengerLat;
  final double passengerLng;
  final List<NearbyDriver> nearbyDrivers;
  final NearbyDriver? preselectedDriver;

  const _RideRequestSheet({
    required this.passengerLat,
    required this.passengerLng,
    required this.nearbyDrivers,
    this.preselectedDriver,
  });

  @override
  State<_RideRequestSheet> createState() => _RideRequestSheetState();
}

class _RideRequestSheetState extends State<_RideRequestSheet> {
  // ── Controllers & focus ───────────────────────────────────────────────────
  final _pickupCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  final _pickupFocus = FocusNode();
  final _destFocus = FocusNode();

  // ── Photon suggestions ────────────────────────────────────────────────────
  List<_PlaceSuggestion> _pickupSuggestions = [];
  List<_PlaceSuggestion> _destSuggestions = [];
  bool _pickupLoading = false;
  bool _destLoading = false;
  Timer? _pickupDebounce;
  Timer? _destDebounce;

  // ── Selected place coordinates ────────────────────────────────────────────
  _LatLng? _pickupLatLng;
  _LatLng? _destLatLng;

  // ── Ride state ────────────────────────────────────────────────────────────
  int _passengers = 1;
  bool _sending = false;

  // ── Fare (only computed when both locations are selected) ─────────────────
  double? _distanceKm; // null = not yet computed

  @override
  void dispose() {
    _pickupCtrl.dispose();
    _destCtrl.dispose();
    _landmarkCtrl.dispose();
    _pickupFocus.dispose();
    _destFocus.dispose();
    _pickupDebounce?.cancel();
    _destDebounce?.cancel();
    super.dispose();
  }

  // ── Photon API ────────────────────────────────────────────────────────────

  Future<void> _searchPhoton(String query, {required bool isPickup}) async {
    if (query.trim().length < 3) {
      setState(() {
        if (isPickup)
          _pickupSuggestions = [];
        else
          _destSuggestions = [];
      });
      return;
    }

    setState(() {
      if (isPickup)
        _pickupLoading = true;
      else
        _destLoading = true;
    });

    try {
      // Bias results toward the passenger's location
      final uri = Uri.parse(
        'https://photon.komoot.io/api/'
        '?q=${Uri.encodeComponent(query)}'
        '&lat=${widget.passengerLat}&lon=${widget.passengerLng}'
        '&limit=5'
        '&lang=en',
      );
      final res = await http.get(uri, headers: {'Accept': 'application/json'});
      if (res.statusCode == 200) {
        final suggestions = _PlaceSuggestion.fromPhoton(
            jsonDecode(res.body) as Map<String, dynamic>);
        if (mounted) {
          setState(() {
            if (isPickup)
              _pickupSuggestions = suggestions;
            else
              _destSuggestions = suggestions;
          });
        }
      }
    } catch (e) {
      debugPrint('Photon error: $e');
    } finally {
      if (mounted) {
        setState(() {
          if (isPickup)
            _pickupLoading = false;
          else
            _destLoading = false;
        });
      }
    }
  }

  void _onPickupChanged(String v) {
    // Clear selected coords when user edits text again
    _pickupLatLng = null;
    _distanceKm = null;
    _pickupDebounce?.cancel();
    _pickupDebounce = Timer(const Duration(milliseconds: 400),
        () => _searchPhoton(v, isPickup: true));
  }

  void _onDestChanged(String v) {
    _destLatLng = null;
    _distanceKm = null;
    _destDebounce?.cancel();
    _destDebounce = Timer(const Duration(milliseconds: 400),
        () => _searchPhoton(v, isPickup: false));
  }

  void _selectPickup(_PlaceSuggestion s) {
    _pickupCtrl.text = s.label;
    _pickupLatLng = _LatLng(s.lat, s.lng);
    setState(() => _pickupSuggestions = []);
    _pickupFocus.unfocus();
    _tryComputeDistance();
  }

  void _selectDest(_PlaceSuggestion s) {
    _destCtrl.text = s.label;
    _destLatLng = _LatLng(s.lat, s.lng);
    setState(() => _destSuggestions = []);
    _destFocus.unfocus();
    _tryComputeDistance();
  }

  /// Compute real distance once both coords are known.
  void _tryComputeDistance() {
    if (_pickupLatLng == null || _destLatLng == null) return;
    final km = _haversineKm(_pickupLatLng!.lat, _pickupLatLng!.lng,
        _destLatLng!.lat, _destLatLng!.lng);
    setState(() => _distanceKm = km);
  }

  // ── Fare helpers ──────────────────────────────────────────────────────────

  /// Round up to nearest km, minimum _kBaseKm
  double get _roundedKm {
    if (_distanceKm == null) return _kBaseKm;
    return (_distanceKm! <= _kBaseKm) ? _kBaseKm : _distanceKm!.ceilToDouble();
  }

  double get _extraSlotCharge => _kExtraSlotFare * (_passengers - 1);
  double get _farePerPassenger => _kBaseFare + _extraSlotCharge;
  double get _total => (_farePerPassenger * _passengers) + _kBookingFee;

  bool get _fareReady => _distanceKm != null;

  String _fmt(double v) => '₱${v.toStringAsFixed(0)}';

  // ── Send to Firestore ─────────────────────────────────────────────────────

  Future<void> _sendRequest() async {
    final pickup = _pickupCtrl.text.trim();
    final dest = _destCtrl.text.trim();

    if (pickup.isEmpty || dest.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Please enter pickup and destination locations.'),
        backgroundColor: Colors.red,
      ));
      return;
    }
    if (_pickupLatLng == null || _destLatLng == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Please select a location from the suggestions.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    setState(() => _sending = true);
    HapticFeedback.mediumImpact();

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final userDoc = uid != null
          ? await FirebaseFirestore.instance.collection('users').doc(uid).get()
          : null;
      final passengerName =
          userDoc?.data()?['fullName'] as String? ?? 'Passenger';

      final db = FirebaseFirestore.instance;

      // ── 1. Create the booking document ──────────────────────────────────
      final bookingRef = await db.collection('bookings').add({
        'passengerId': uid,
        'passengerName': passengerName,
        'passengerLat': widget.passengerLat,
        'passengerLng': widget.passengerLng,
        'driverId': widget.preselectedDriver?.uid,
        'originName': pickup,
        'originLat': _pickupLatLng!.lat,
        'originLng': _pickupLatLng!.lng,
        'destName': dest,
        'destLat': _destLatLng!.lat,
        'destLng': _destLatLng!.lng,
        'landmark': _landmarkCtrl.text.trim(),
        'passengers': _passengers,
        'distanceKm': _distanceKm,
        'baseFare': _kBaseFare,
        'extraSlotFare': _extraSlotCharge,
        'farePerPassenger': _farePerPassenger,
        'totalFare': _total,
        'bookingFee': _kBookingFee,
        'paymentMethod': 'cash',
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // ── 2. Write notification to the targeted driver's subcollection ─────
      final targetDriverUid = widget.preselectedDriver?.uid;
      if (targetDriverUid != null) {
        await db
            .collection('users')
            .doc(targetDriverUid)
            .collection('notifications')
            .add({
          'type': 'ride_request',
          'title': 'New Ride Request',
          'body': '$passengerName is requesting a ride from $pickup to $dest',
          'bookingId': bookingRef.id,
          'fare': _total,
          'passengers': _passengers,
          'originName': pickup,
          'destName': dest,
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Text(widget.preselectedDriver != null
              ? 'Request sent to ${widget.preselectedDriver!.name}!'
              : 'Ride request sent! Looking for a driver…'),
        ]),
        backgroundColor: kGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      debugPrint('Send ride request error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Failed to send request. Please try again.'),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      maxChildSize: 0.97,
      minChildSize: 0.55,
      builder: (_, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: kWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: const Color(0xFFDDDDDD),
                  borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: kHPad),
              child: Row(
                children: [
                  Text('Book a Ride',
                      style: kPoppins(
                          size: 20, weight: FontWeight.w700, color: kBlack)),
                  const Spacer(),
                  _TapScale(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                          color: kLightGrey, shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded,
                          size: 18, color: kBlack),
                    ),
                  ),
                ],
              ),
            ),

            // Driver chip
            if (widget.preselectedDriver != null) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kHPad),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: kYellow.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: kYellow.withOpacity(0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.electric_rickshaw_rounded,
                          size: 16, color: kYellow),
                      const SizedBox(width: 8),
                      Text('Requesting: ${widget.preselectedDriver!.name}',
                          style: kInter(
                              size: 12,
                              weight: FontWeight.w600,
                              color: kYellow)),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 4),
            const Divider(height: 16),

            // Scrollable body
            Expanded(
              child: SingleChildScrollView(
                controller: scrollCtrl,
                padding: EdgeInsets.fromLTRB(kHPad, 4, kHPad, bottomPad + 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Pickup ──────────────────────────────────────────────
                    _SectionLabel(label: 'WHERE ARE YOU?'),
                    const SizedBox(height: 8),
                    _AutocompleteField(
                      controller: _pickupCtrl,
                      focusNode: _pickupFocus,
                      hint: 'Enter your pickup location',
                      icon: Icons.radio_button_checked_rounded,
                      iconColor: kYellow,
                      isLoading: _pickupLoading,
                      suggestions: _pickupSuggestions,
                      onChanged: _onPickupChanged,
                      onSuggestionTap: _selectPickup,
                      isSelected: _pickupLatLng != null,
                    ),

                    const SizedBox(height: 14),

                    // ── Destination ─────────────────────────────────────────
                    _SectionLabel(label: 'WHERE TO?'),
                    const SizedBox(height: 8),
                    _AutocompleteField(
                      controller: _destCtrl,
                      focusNode: _destFocus,
                      hint: 'Enter your destination',
                      icon: Icons.location_on_rounded,
                      iconColor: kGrey,
                      isLoading: _destLoading,
                      suggestions: _destSuggestions,
                      onChanged: _onDestChanged,
                      onSuggestionTap: _selectDest,
                      isSelected: _destLatLng != null,
                    ),

                    const SizedBox(height: 14),

                    // ── Landmark ────────────────────────────────────────────
                    _SectionLabel(
                        label: 'LANDMARK / NOTES FOR DRIVER',
                        badge: 'Helps driver find you faster'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _landmarkCtrl,
                      style: kInter(size: 13),
                      decoration: InputDecoration(
                        hintText:
                            'e.g. beside 7-Eleven, blue gate, 2nd house on left...',
                        hintStyle: kInter(size: 12, color: kGrey),
                        prefixIcon: const Icon(Icons.push_pin_rounded,
                            color: kYellow, size: 18),
                        filled: true,
                        fillColor: kYellow.withOpacity(0.05),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                              color: kYellow.withOpacity(0.35), width: 1.2),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: kYellow, width: 1.5),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // ── Passengers + Payment ────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SectionLabel(label: 'PASSENGERS'),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: kWhite,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: kBorder, width: 1.2),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    _TapScale(
                                      onTap: () {
                                        if (_passengers > 1) {
                                          setState(() => _passengers--);
                                          HapticFeedback.selectionClick();
                                        }
                                      },
                                      child: Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: kLightGrey,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.remove,
                                            size: 16, color: kBlack),
                                      ),
                                    ),
                                    Text('$_passengers',
                                        style: kPoppins(
                                            size: 16, weight: FontWeight.w700)),
                                    _TapScale(
                                      onTap: () {
                                        if (_passengers < 6) {
                                          setState(() => _passengers++);
                                          HapticFeedback.selectionClick();
                                        }
                                      },
                                      child: Container(
                                        width: 30,
                                        height: 30,
                                        decoration: BoxDecoration(
                                          color: kLightGrey,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.add,
                                            size: 16, color: kBlack),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SectionLabel(label: 'PAYMENT'),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 14),
                                decoration: BoxDecoration(
                                  color: kWhite,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: kBorder, width: 1.2),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                        Icons.account_balance_wallet_rounded,
                                        size: 18,
                                        color: kBlack),
                                    const SizedBox(width: 8),
                                    Text('Cash',
                                        style: kPoppins(
                                            size: 14, weight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // ── Fare breakdown — only shown once both locations are selected ──
                    if (_fareReady)
                      _FareBreakdown(
                        distanceKm: _distanceKm!,
                        roundedKm: _roundedKm,
                        passengers: _passengers,
                        extraSlotFare: _kExtraSlotFare,
                        farePerPassenger: _farePerPassenger,
                        bookingFee: _kBookingFee,
                        total: _total,
                      )
                    else
                      // Placeholder shown while locations not yet confirmed
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            vertical: 20, horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1E),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            const Icon(Icons.receipt_long_rounded,
                                color: kYellow, size: 28),
                            const SizedBox(height: 10),
                            Text(
                              'Fare will appear here',
                              style: kPoppins(
                                  size: 13,
                                  weight: FontWeight.w600,
                                  color: Colors.white70),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Select your pickup and destination\nto see the fare breakdown.',
                              style: kInter(size: 11.5, color: Colors.white38),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),

            // ── Sticky Send button ────────────────────────────────────────
            Container(
              padding: EdgeInsets.fromLTRB(
                  kHPad, 12, kHPad, 16 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                color: kWhite,
                boxShadow: [
                  BoxShadow(
                      color: kBlack.withOpacity(0.06),
                      blurRadius: 12,
                      offset: const Offset(0, -4)),
                ],
              ),
              child: _TapScale(
                onTap: _sending ? () {} : _sendRequest,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 54,
                  decoration: BoxDecoration(
                    color: _sending ? kYellow.withOpacity(0.6) : kYellow,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                          color: kYellow.withOpacity(0.40),
                          blurRadius: 14,
                          offset: const Offset(0, 5)),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_sending)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: kWhite, strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.send_rounded, color: kWhite, size: 18),
                      const SizedBox(width: 10),
                      Text(
                        _sending
                            ? 'Sending…'
                            : _fareReady
                                ? 'Send Ride Request  •  ${_fmt(_total)}'
                                : 'Send Ride Request',
                        style: kPoppins(
                            size: 14, weight: FontWeight.w700, color: kWhite),
                      ),
                    ],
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

// ─── Autocomplete Field with Photon suggestions ───────────────────────────────

class _AutocompleteField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final IconData icon;
  final Color iconColor;
  final bool isLoading;
  final bool isSelected;
  final List<_PlaceSuggestion> suggestions;
  final ValueChanged<String> onChanged;
  final ValueChanged<_PlaceSuggestion> onSuggestionTap;

  const _AutocompleteField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.icon,
    required this.iconColor,
    required this.isLoading,
    required this.isSelected,
    required this.suggestions,
    required this.onChanged,
    required this.onSuggestionTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          style: kInter(size: 13),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: kInter(size: 12.5, color: kGrey),
            prefixIcon: Icon(icon, color: iconColor, size: 18),
            // Green checkmark suffix when a suggestion has been selected
            suffixIcon: isLoading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: kYellow),
                    ),
                  )
                : isSelected
                    ? const Icon(Icons.check_circle_rounded,
                        color: kGreen, size: 18)
                    : null,
            filled: true,
            fillColor: kLightGrey,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: isSelected ? kGreen : kBorder,
                width: isSelected ? 1.5 : 1.2,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: kYellow, width: 1.5),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),

        // Suggestions dropdown
        if (suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: kWhite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kBorder),
              boxShadow: [
                BoxShadow(
                  color: kBlack.withOpacity(0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: suggestions.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: kBorder),
              itemBuilder: (_, i) {
                final s = suggestions[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onSuggestionTap(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.place_rounded,
                            size: 16, color: kYellow),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.label,
                            style: kInter(size: 12.5),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ─── Fare Breakdown ───────────────────────────────────────────────────────────

class _FareBreakdown extends StatelessWidget {
  final double distanceKm;
  final double roundedKm;
  final int passengers;
  final double extraSlotFare;
  final double farePerPassenger;
  final double bookingFee;
  final double total;

  const _FareBreakdown({
    required this.distanceKm,
    required this.roundedKm,
    required this.passengers,
    required this.extraSlotFare,
    required this.farePerPassenger,
    required this.bookingFee,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final extraPassengers = passengers - 1;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: kYellow.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.receipt_long_rounded,
                    size: 16, color: kYellow),
              ),
              const SizedBox(width: 10),
              Text('Fare Breakdown',
                  style: kPoppins(
                      size: 14, weight: FontWeight.w700, color: kYellow)),
            ],
          ),
          const SizedBox(height: 16),
          _FareRow(
            label: 'Distance',
            value:
                '${distanceKm.toStringAsFixed(2)} km  →  ${roundedKm.toStringAsFixed(0)} km',
            valueColor: Colors.white70,
          ),
          _FareRow(
            label: 'Base fare (first ${_kBaseKm.toStringAsFixed(0)} km)',
            value: '₱${_kBaseFare.toStringAsFixed(0)}',
          ),
          if (extraPassengers > 0)
            _FareRow(
              label:
                  '+₱${extraSlotFare.toStringAsFixed(0)} × $extraPassengers extra slot(s)',
              value: '₱${(extraSlotFare * extraPassengers).toStringAsFixed(0)}',
            ),
          _FareRow(
            label: 'Fare per passenger',
            value: '₱${farePerPassenger.toStringAsFixed(0)}',
          ),
          _FareRow(
            label: '× $passengers passenger(s)',
            value: '₱${(farePerPassenger * passengers).toStringAsFixed(0)}',
          ),
          _FareRow(
            label: 'Driver booking fee',
            value: '₱${bookingFee.toStringAsFixed(0)}',
          ),
          const SizedBox(height: 10),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('TOTAL',
                  style: kInter(
                      size: 12,
                      weight: FontWeight.w700,
                      color: Colors.white54)),
              Text('₱${total.toStringAsFixed(0)}',
                  style: kPoppins(
                      size: 26, weight: FontWeight.w800, color: kYellow)),
            ],
          ),
        ],
      ),
    );
  }
}

class _FareRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _FareRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: kInter(size: 12.5, color: Colors.white60)),
          Text(value,
              style: kInter(
                  size: 12.5,
                  weight: FontWeight.w600,
                  color: valueColor ?? Colors.white)),
        ],
      ),
    );
  }
}

// ─── Section Label ────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final String? badge;
  const _SectionLabel({required this.label, this.badge});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label,
            style: kInter(size: 10.5, weight: FontWeight.w700, color: kGrey)),
        if (badge != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: kYellow.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(badge!,
                style:
                    kInter(size: 9.5, weight: FontWeight.w600, color: kYellow)),
          ),
        ],
      ],
    );
  }
}

// ─── Top Bar ──────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final VoidCallback onBack;
  const _TopBar({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kHPad, vertical: 12),
      child: Row(
        children: [
          _TapScale(
            onTap: onBack,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: kWhite,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                      color: kBlack.withOpacity(0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 2)),
                ],
              ),
              child:
                  const Icon(Icons.arrow_back_rounded, size: 20, color: kBlack),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: kWhite,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                    color: kBlack.withOpacity(0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 2)),
              ],
            ),
            child: SvgPicture.asset(
              'assets/hatodhublogo.svg',
              height: 26,
              placeholderBuilder: (_) => const Icon(
                  Icons.electric_rickshaw_rounded,
                  size: 24,
                  color: kYellow),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Nearby Badge ─────────────────────────────────────────────────────────────

class _NearbyBadge extends StatelessWidget {
  final int count;
  const _NearbyBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: kBlack.withOpacity(0.12),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration:
                const BoxDecoration(color: kGreen, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text('$count nearby',
              style:
                  kInter(size: 11.5, weight: FontWeight.w600, color: kBlack)),
        ],
      ),
    );
  }
}

// ─── Driver Card ──────────────────────────────────────────────────────────────

class _DriverCard extends StatelessWidget {
  final NearbyDriver driver;
  final bool isAssigned;
  final double distKm;
  final VoidCallback onRequestTap;

  const _DriverCard({
    required this.driver,
    required this.isAssigned,
    required this.distKm,
    required this.onRequestTap,
  });

  String get _distText => distKm < 1
      ? '${(distKm * 1000).toStringAsFixed(0)} m away'
      : '${distKm.toStringAsFixed(1)} km away';

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(16),
        border: isAssigned
            ? Border.all(color: kYellow, width: 2)
            : Border.all(color: kBorder),
        boxShadow: [
          BoxShadow(
              color: kBlack.withOpacity(isAssigned ? 0.10 : 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar with rating badge
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: isAssigned ? kYellow : kBorder, width: 2),
                      color: kLightGrey,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/user_avatar.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const Icon(
                            Icons.person_rounded,
                            size: 28,
                            color: kGrey),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: kYellow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                size: 8, color: kWhite),
                            const SizedBox(width: 2),
                            Text(driver.rating.toStringAsFixed(1),
                                style: kInter(
                                    size: 8,
                                    weight: FontWeight.w700,
                                    color: kWhite)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(driver.name,
                              style:
                                  kPoppins(size: 14, weight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (isAssigned)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: kYellow.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('Your Driver',
                                style: kInter(
                                    size: 9.5,
                                    weight: FontWeight.w700,
                                    color: kYellow)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.near_me_rounded,
                            size: 11, color: kGrey),
                        const SizedBox(width: 3),
                        Text(_distText, style: kInter(size: 11, color: kGrey)),
                        const SizedBox(width: 10),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                              color: kGreen, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 4),
                        Text('Online',
                            style: kInter(
                                size: 11,
                                weight: FontWeight.w500,
                                color: kGreen)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Chat / Call
              Column(
                children: [
                  _ActionBtn(
                    icon: Icons.chat_bubble_outline_rounded,
                    onTap: () => HapticFeedback.lightImpact(),
                  ),
                  const SizedBox(height: 8),
                  _ActionBtn(
                    icon: Icons.phone_outlined,
                    onTap: () => HapticFeedback.lightImpact(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Request button
          _TapScale(
            onTap: onRequestTap,
            child: Container(
              width: double.infinity,
              height: 40,
              decoration: BoxDecoration(
                color: kYellow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.send_rounded, color: kWhite, size: 15),
                  const SizedBox(width: 7),
                  Text('Request This Driver',
                      style: kPoppins(
                          size: 12.5, weight: FontWeight.w700, color: kWhite)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.electric_rickshaw_rounded,
              size: 64, color: kGrey.withOpacity(0.4)),
          const SizedBox(height: 16),
          Text('No pedicabs nearby',
              style: kPoppins(size: 16, weight: FontWeight.w600, color: kGrey)),
          const SizedBox(height: 6),
          Text(
            'No online drivers found within\n'
            '${_kNearbyRadiusKm.toStringAsFixed(0)} km of your location.',
            style: kInter(size: 12, color: kGrey),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─── Action Button ────────────────────────────────────────────────────────────

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _ActionBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _TapScale(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: kLightGrey,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kBorder),
        ),
        child: Icon(icon, size: 19, color: kBlack),
      ),
    );
  }
}
