import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'dart:math';
import 'booking_waiting_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// COLORS
// ─────────────────────────────────────────────────────────────────────────────

class AppColors {
  static const Color yellow = Color(0xFFFEBA17);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF272727);
  static const Color lightGrey = Color(0xFFF5F5F5);
  static const Color greyText = Color(0xFF9E9E9E);
  static const Color divider = Color(0xFFEEEEEE);
  static const Color yellowSoft = Color(0xFFFFF8E7);
}

// ─────────────────────────────────────────────────────────────────────────────
// TEXT STYLES
// ─────────────────────────────────────────────────────────────────────────────

class AppTextStyles {
  static TextStyle heading1 = GoogleFonts.poppins(
      fontSize: 28, fontWeight: FontWeight.bold, color: AppColors.black);
  static TextStyle heading3 = GoogleFonts.poppins(
      fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.black);
  static TextStyle cardTitle = GoogleFonts.poppins(
      fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.black);
  static TextStyle boldSmall = GoogleFonts.poppins(
      fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.black);
  static TextStyle boldLocation = GoogleFonts.poppins(
      fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.black);
  static TextStyle buttonText = GoogleFonts.poppins(
      fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.white);
  static TextStyle subtext = GoogleFonts.inter(
      fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.greyText);
  static TextStyle subtextWhite = GoogleFonts.inter(
      fontSize: 13, fontWeight: FontWeight.w400, color: Color(0xCCFFFFFF));
  static TextStyle labelSmall = GoogleFonts.inter(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: AppColors.greyText,
      letterSpacing: 0.8);
  static TextStyle bodyLight = GoogleFonts.inter(
      fontSize: 14, fontWeight: FontWeight.w300, color: AppColors.black);
  static TextStyle inputHint = GoogleFonts.inter(
      fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.greyText);
}

// ─────────────────────────────────────────────────────────────────────────────
// TRIP TYPE
// ─────────────────────────────────────────────────────────────────────────────

enum TripType { oneWay, roundTrip }

// ─────────────────────────────────────────────────────────────────────────────
// FARE CALCULATOR
// ─────────────────────────────────────────────────────────────────────────────

class FareCalculator {
  static const double baseFare = 17.0;
  static const double extraPerSlot = 5.0;
  static const double kmPerSlot = 3.0;
  static const double driverBookingFee = 10.0;

  static double haversineKm(
      double lat1, double lng1, double lat2, double lng2) {
    const r = 6371.0;
    final dLat = _rad(lat2 - lat1);
    final dLng = _rad(lng2 - lng1);
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_rad(lat1)) * cos(_rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  static double _rad(double deg) => deg * pi / 180;

  static FareBreakdown calculate({
    required double distanceKm,
    required int passengers,
  }) {
    final int ceiledKm = distanceKm.ceil();
    final int extraSlots = (ceiledKm / kmPerSlot).floor();
    final double farePerPax = baseFare + (extraSlots * extraPerSlot);
    final double subtotal = farePerPax * passengers;
    final double total = subtotal + driverBookingFee;
    return FareBreakdown(
      rawDistanceKm: distanceKm,
      ceiledKm: ceiledKm,
      baseFare: baseFare,
      extraSlots: extraSlots,
      farePerPax: farePerPax,
      passengers: passengers,
      subtotal: subtotal,
      driverBookingFee: driverBookingFee,
      total: total,
    );
  }

  static RoundTripFare calculateRoundTrip({
    required List<PhotonPlace> stops,
    required int passengers,
  }) {
    assert(stops.length >= 2);
    final List<TripLegFare> legs = [];

    for (int i = 0; i < stops.length - 1; i++) {
      final dist = haversineKm(
        stops[i].lat,
        stops[i].lng,
        stops[i + 1].lat,
        stops[i + 1].lng,
      );
      final breakdown = calculate(distanceKm: dist, passengers: passengers);
      legs.add(TripLegFare(
        fromName: stops[i].name,
        toName: stops[i + 1].name,
        fare: breakdown,
        legIndex: i,
      ));
    }

    final returnDist = haversineKm(
      stops.last.lat,
      stops.last.lng,
      stops.first.lat,
      stops.first.lng,
    );
    final returnBreakdown =
        calculate(distanceKm: returnDist, passengers: passengers);
    legs.add(TripLegFare(
      fromName: stops.last.name,
      toName: stops.first.name,
      fare: returnBreakdown,
      legIndex: legs.length,
      isReturn: true,
    ));

    final double grandTotal = legs.fold(0, (sum, l) => sum + l.fare.total);
    return RoundTripFare(legs: legs, grandTotal: grandTotal);
  }
}

class FareBreakdown {
  final double rawDistanceKm;
  final int ceiledKm;
  final double baseFare;
  final int extraSlots;
  final double farePerPax;
  final int passengers;
  final double subtotal;
  final double driverBookingFee;
  final double total;

  const FareBreakdown({
    required this.rawDistanceKm,
    required this.ceiledKm,
    required this.baseFare,
    required this.extraSlots,
    required this.farePerPax,
    required this.passengers,
    required this.subtotal,
    required this.driverBookingFee,
    required this.total,
  });
}

class TripLegFare {
  final String fromName;
  final String toName;
  final FareBreakdown fare;
  final int legIndex;
  final bool isReturn;

  const TripLegFare({
    required this.fromName,
    required this.toName,
    required this.fare,
    required this.legIndex,
    this.isReturn = false,
  });

  String get label {
    if (isReturn) return 'Return';
    return 'Trip ${legIndex + 1}';
  }
}

class RoundTripFare {
  final List<TripLegFare> legs;
  final double grandTotal;

  const RoundTripFare({required this.legs, required this.grandTotal});
}

// ─────────────────────────────────────────────────────────────────────────────
// PLACE MODEL
// ─────────────────────────────────────────────────────────────────────────────

class PhotonPlace {
  final String name;
  final String address;
  final double lat;
  final double lng;

  const PhotonPlace({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  String get displayName => address.isNotEmpty ? '$name, $address' : name;
}

// ─────────────────────────────────────────────────────────────────────────────
// NOMINATIM SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class PhotonService {
  static const String _userAgent =
      'HatodHub/1.0 (gabihanmerantoneth@gmail.com)';

  // Bias center: Panabo City, Davao del Norte
  static const double _lat = 7.3081;
  static const double _lng = 125.6845;

  // Panabo City + surrounding Davao del Norte area only
  // min_lon, min_lat, max_lon, max_lat
  static const String _viewbox = '125.55,7.15,125.85,7.50';

  static Future<List<PhotonPlace>> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return [];

    final uri = Uri.parse(
      'https://nominatim.openstreetmap.org/search'
      '?q=${Uri.encodeQueryComponent(q)}'
      '&format=jsonv2'
      '&addressdetails=1'
      '&namedetails=1'
      '&limit=10'
      '&countrycodes=ph'
      '&viewbox=$_viewbox'
      '&bounded=1' // strictly within Panabo area only
      '&dedupe=1'
      '&featuretype=settlement'
      '&accept-language=en',
    );

    try {
      final res = await http.get(
        uri,
        headers: {
          'User-Agent': _userAgent,
          'Accept': 'application/json',
          'Accept-Language': 'en',
          'Referer': 'https://hatodhub.app',
        },
      ).timeout(
        const Duration(seconds: 12),
        onTimeout: () {
          debugPrint('[Nominatim] Timed out for: "$q"');
          throw Exception('Search timed out — check internet connection');
        },
      );

      debugPrint('[Nominatim] Status ${res.statusCode} for "$q"');

      if (res.statusCode == 429) {
        debugPrint('[Nominatim] Rate limited! Slow down requests.');
        return [];
      }

      if (res.statusCode != 200) {
        debugPrint('[Nominatim] Unexpected status: ${res.statusCode}');
        debugPrint('[Nominatim] Body: ${res.body}');
        return [];
      }

      final List<dynamic> raw = jsonDecode(res.body) as List? ?? [];
      debugPrint('[Nominatim] ${raw.length} raw results for "$q"');

      if (raw.isEmpty) return [];

      final results = <PhotonPlace>[];

      for (final item in raw) {
        final lat = double.tryParse(item['lat']?.toString() ?? '');
        final lng = double.tryParse(item['lon']?.toString() ?? '');
        if (lat == null || lng == null) continue;

        final address = item['address'] as Map<String, dynamic>? ?? {};
        final nameDetails = item['namedetails'] as Map<String, dynamic>? ?? {};

        String name =
            (nameDetails['name'] ?? item['name'] ?? '').toString().trim();
        if (name.isEmpty) {
          name = (address['amenity'] ??
                  address['building'] ??
                  address['road'] ??
                  address['neighbourhood'] ??
                  address['suburb'] ??
                  address['village'] ??
                  item['display_name'] ??
                  '')
              .toString()
              .trim();
        }
        if (name.isEmpty) continue;

        final addressParts = <String>[];

        final road = (address['road'] ?? '').toString().trim();
        if (road.isNotEmpty && road != name) addressParts.add(road);

        final suburb = (address['suburb'] ??
                address['neighbourhood'] ??
                address['quarter'] ??
                address['village'] ??
                address['hamlet'] ??
                '')
            .toString()
            .trim();
        if (suburb.isNotEmpty && suburb != name) addressParts.add(suburb);

        final city = (address['city'] ??
                address['town'] ??
                address['municipality'] ??
                '')
            .toString()
            .trim();
        if (city.isNotEmpty && city != name) addressParts.add(city);

        final province =
            (address['province'] ?? address['state'] ?? '').toString().trim();
        if (province.isNotEmpty) addressParts.add(province);

        results.add(PhotonPlace(
          name: name,
          address: addressParts.join(', '),
          lat: lat,
          lng: lng,
        ));
      }

      debugPrint('[Nominatim] ${results.length} valid results returned');
      return results;
    } on Exception catch (e) {
      debugPrint('[Nominatim] Error: $e');
      return [];
    } catch (e, stack) {
      debugPrint('[Nominatim] Unexpected error: $e\n$stack');
      return [];
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BOOKING SERVICE
// ─────────────────────────────────────────────────────────────────────────────

class BookingService {
  static final _db = FirebaseFirestore.instance;

  static Future<String> createBooking({
    required String passengerName,
    required PhotonPlace origin,
    required PhotonPlace destination,
    required String landmark,
    required int passengers,
    required FareBreakdown fare,
    required TripType tripType,
    List<PhotonPlace>? additionalStops,
    RoundTripFare? roundTripFare,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('User not logged in.');

    final docRef = await _db.collection('bookings').add({
      'passengerId': user.uid,
      'passengerName': passengerName,
      'tripType': tripType == TripType.roundTrip ? 'round_trip' : 'one_way',
      'originName': origin.displayName,
      'originLat': origin.lat,
      'originLng': origin.lng,
      'destName': destination.displayName,
      'destLat': destination.lat,
      'destLng': destination.lng,
      if (additionalStops != null && additionalStops.isNotEmpty)
        'additionalStops': additionalStops
            .map((s) => {
                  'name': s.displayName,
                  'lat': s.lat,
                  'lng': s.lng,
                })
            .toList(),
      'landmark': landmark,
      'passengers': passengers,
      'paymentMethod': 'Cash',
      'distanceKm': fare.rawDistanceKm,
      'ceiledKm': fare.ceiledKm,
      'baseFare': fare.baseFare,
      'extraSlots': fare.extraSlots,
      'farePerPax': fare.farePerPax,
      'subtotal': fare.subtotal,
      'driverBookingFee': fare.driverBookingFee,
      'totalFare': tripType == TripType.roundTrip && roundTripFare != null
          ? roundTripFare.grandTotal
          : fare.total,
      if (roundTripFare != null)
        'roundTripLegs': roundTripFare.legs
            .map((l) => {
                  'from': l.fromName,
                  'to': l.toName,
                  'distanceKm': l.fare.rawDistanceKm,
                  'totalFare': l.fare.total,
                  'isReturn': l.isReturn,
                })
            .toList(),
      'status': 'pending',
      'driverId': null,
      'driverName': null,
      'driverPhone': null,
      'createdAt': FieldValue.serverTimestamp(),
      'acceptedAt': null,
      'completedAt': null,
      'cancelledAt': null,
    });

    return docRef.id;
  }

  static Future<void> cancelBooking(String bookingId) async {
    await _db.collection('bookings').doc(bookingId).update({
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATED TAP WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class AnimatedTapWidget extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;
  const AnimatedTapWidget(
      {super.key, required this.child, this.onTap, this.scaleDown = 0.93});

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
        reverseDuration: const Duration(milliseconds: 190));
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
// YELLOW ICON BUBBLE
// ─────────────────────────────────────────────────────────────────────────────

class YellowIconBubble extends StatelessWidget {
  final IconData icon;
  final double size;
  const YellowIconBubble({super.key, required this.icon, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          color: AppColors.yellow, borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, color: AppColors.black, size: size * 0.52),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DASHED VERTICAL LINE
// ─────────────────────────────────────────────────────────────────────────────

class DashedVerticalLine extends StatelessWidget {
  final double height;
  const DashedVerticalLine({super.key, this.height = 32});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 38,
        height: height,
        child: CustomPaint(painter: _DashedLinePainter()),
      );
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.yellow
      ..strokeWidth = 2;
    double y = 0;
    while (y < size.height) {
      canvas.drawLine(
          Offset(size.width / 2, y), Offset(size.width / 2, y + 5), paint);
      y += 9;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// COUNTER BUTTON
// ─────────────────────────────────────────────────────────────────────────────

class _CounterButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CounterButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AnimatedTapWidget(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: AppColors.yellow.withOpacity(0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.yellow, width: 1.5),
        ),
        child: Icon(icon, size: 16, color: AppColors.black),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOCATION SEARCH FIELD
// ─────────────────────────────────────────────────────────────────────────────

class _LocationField extends StatefulWidget {
  final String hint;
  final PhotonPlace? initialPlace;
  final ValueChanged<PhotonPlace> onPlaceSelected;

  const _LocationField({
    required this.hint,
    required this.onPlaceSelected,
    this.initialPlace,
  });

  @override
  State<_LocationField> createState() => _LocationFieldState();
}

class _LocationFieldState extends State<_LocationField> {
  late TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();
  final LayerLink _link = LayerLink();
  OverlayEntry? _overlay;
  List<PhotonPlace> _suggestions = [];
  bool _loading = false;
  bool _hasError = false;
  Timer? _debounce;
  bool _selectingFromOverlay = false;

  static const Duration _debounceDuration = Duration(milliseconds: 600);

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialPlace?.displayName ?? '');
    _focus.addListener(() {
      if (!_focus.hasFocus && !_selectingFromOverlay) {
        _removeOverlay();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      _removeOverlay();
      setState(() {
        _suggestions = [];
        _hasError = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _hasError = false;
    });

    _debounce = Timer(_debounceDuration, () async {
      if (!mounted) return;

      final results = await PhotonService.search(value);

      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _loading = false;
        _hasError = results.isEmpty && value.trim().length >= 2;
      });

      if (results.isNotEmpty) {
        _buildOverlay();
      } else {
        _buildEmptyOverlay(value.trim());
      }
    });
  }

  void _selectPlace(PhotonPlace place) {
    _selectingFromOverlay = false;
    _removeOverlay();
    _ctrl.text = place.displayName;
    _ctrl.selection =
        TextSelection.fromPosition(TextPosition(offset: _ctrl.text.length));
    _focus.unfocus();
    setState(() {
      _suggestions = [];
      _hasError = false;
    });
    widget.onPlaceSelected(place);
  }

  void _buildOverlay() {
    _removeOverlay();
    if (_suggestions.isEmpty || !mounted) return;

    _overlay = OverlayEntry(
      builder: (_) => Positioned(
        width: MediaQuery.of(context).size.width - 40 - 52,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          offset: const Offset(0, 6),
          child: Material(
            elevation: 10,
            borderRadius: BorderRadius.circular(14),
            color: AppColors.white,
            shadowColor: AppColors.black.withOpacity(0.12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, __) => const Divider(
                      height: 1, color: AppColors.divider, indent: 46),
                  itemBuilder: (_, i) {
                    final s = _suggestions[i];
                    return GestureDetector(
                      onTapDown: (_) {
                        _selectingFromOverlay = true;
                        _selectPlace(s);
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Icon(Icons.location_on_outlined,
                                color: AppColors.greyText, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: RichText(
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                text: TextSpan(
                                  children: [
                                    TextSpan(
                                      text: s.name,
                                      style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.black,
                                      ),
                                    ),
                                    if (s.address.isNotEmpty)
                                      TextSpan(
                                        text: '\n${s.address}',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w400,
                                          color: AppColors.greyText,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_overlay!);
  }

  void _buildEmptyOverlay(String query) {
    _removeOverlay();
    if (!mounted) return;

    _overlay = OverlayEntry(
      builder: (_) => Positioned(
        width: MediaQuery.of(context).size.width - 40 - 52,
        child: CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          offset: const Offset(0, 6),
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(14),
            color: AppColors.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.search_off_rounded,
                      color: AppColors.greyText.withOpacity(0.6), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No places found for "$query".\nTry a more specific name.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppColors.greyText,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay?.dispose();
    _overlay = null;
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          TextField(
            controller: _ctrl,
            focusNode: _focus,
            style: AppTextStyles.bodyLight,
            cursorColor: AppColors.yellow,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: AppTextStyles.inputHint,
              isDense: true,
              contentPadding: const EdgeInsets.only(bottom: 6, right: 28),
              border: const UnderlineInputBorder(
                  borderSide: BorderSide(color: AppColors.divider)),
              enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: AppColors.divider)),
              focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: AppColors.yellow, width: 2)),
            ),
          ),
          if (_loading)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.yellow),
            )
          else if (_ctrl.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _ctrl.clear();
                _removeOverlay();
                setState(() {
                  _suggestions = [];
                  _hasError = false;
                });
              },
              child: const Icon(Icons.close_rounded,
                  size: 16, color: AppColors.greyText),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TRIP TYPE TOGGLE
// ─────────────────────────────────────────────────────────────────────────────

class _TripTypeToggle extends StatelessWidget {
  final TripType selected;
  final ValueChanged<TripType> onChanged;

  const _TripTypeToggle({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.lightGrey,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _tab(TripType.oneWay, Icons.arrow_forward_rounded, 'One Way'),
          _tab(TripType.roundTrip, Icons.loop_rounded, 'Round Trip'),
        ],
      ),
    );
  }

  Widget _tab(TripType type, IconData icon, String label) {
    final isSelected = selected == type;
    return Expanded(
      child: AnimatedTapWidget(
        onTap: () => onChanged(type),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.yellow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.yellow.withOpacity(0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    )
                  ]
                : [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 15,
                  color: isSelected ? AppColors.black : AppColors.greyText),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? AppColors.black : AppColors.greyText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LANDMARK FIELD
// ─────────────────────────────────────────────────────────────────────────────

class _LandmarkField extends StatelessWidget {
  final TextEditingController controller;
  const _LandmarkField({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.yellowSoft,
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: AppColors.yellow.withOpacity(0.5), width: 1.5),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.push_pin_rounded, color: AppColors.yellow, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              style: AppTextStyles.bodyLight,
              cursorColor: AppColors.yellow,
              maxLines: 2,
              minLines: 1,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: 'e.g. beside 7-Eleven, blue gate, 2nd house on left…',
                hintStyle: AppTextStyles.inputHint.copyWith(fontSize: 12),
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FARE SUMMARY CARD — One Way
// ─────────────────────────────────────────────────────────────────────────────

class _FareSummaryCard extends StatelessWidget {
  final FareBreakdown fare;
  const _FareSummaryCard({required this.fare});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.black,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: AppColors.black.withOpacity(0.18),
              blurRadius: 14,
              offset: const Offset(0, 5))
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.receipt_long_rounded,
                color: AppColors.yellow, size: 18),
            const SizedBox(width: 8),
            Text("Fare Breakdown",
                style:
                    AppTextStyles.boldSmall.copyWith(color: AppColors.yellow)),
          ]),
          const SizedBox(height: 12),
          _row("Distance",
              "${fare.rawDistanceKm.toStringAsFixed(2)} km  →  ${fare.ceiledKm} km"),
          _row(
              "Base fare (first 3 km)", "₱${fare.baseFare.toStringAsFixed(0)}"),
          if (fare.extraSlots > 0)
            _row("+₱5 × ${fare.extraSlots} extra slot(s)",
                "₱${(fare.extraSlots * 5).toStringAsFixed(0)}"),
          _row("Fare per passenger", "₱${fare.farePerPax.toStringAsFixed(0)}"),
          _row("× ${fare.passengers} passenger(s)",
              "₱${fare.subtotal.toStringAsFixed(0)}"),
          _row("Driver booking fee",
              "₱${fare.driverBookingFee.toStringAsFixed(0)}"),
          const SizedBox(height: 8),
          const Divider(color: Colors.white24),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("TOTAL",
                  style: AppTextStyles.labelSmall
                      .copyWith(color: Colors.white70, letterSpacing: 1)),
              Text("₱${fare.total.toStringAsFixed(0)}",
                  style:
                      AppTextStyles.heading3.copyWith(color: AppColors.yellow)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
                child: Text(label,
                    style:
                        AppTextStyles.subtext.copyWith(color: Colors.white54))),
            const SizedBox(width: 8),
            Text(value,
                style: AppTextStyles.boldSmall.copyWith(color: Colors.white)),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// ROUND TRIP FARE SUMMARY CARD
// ─────────────────────────────────────────────────────────────────────────────

class _RoundTripFareSummaryCard extends StatefulWidget {
  final RoundTripFare roundTripFare;
  const _RoundTripFareSummaryCard({required this.roundTripFare});

  @override
  State<_RoundTripFareSummaryCard> createState() =>
      _RoundTripFareSummaryCardState();
}

class _RoundTripFareSummaryCardState extends State<_RoundTripFareSummaryCard> {
  int? _expandedLeg;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.black,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: AppColors.black.withOpacity(0.18),
              blurRadius: 14,
              offset: const Offset(0, 5))
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.receipt_long_rounded,
                color: AppColors.yellow, size: 18),
            const SizedBox(width: 8),
            Text("Round Trip Fare Breakdown",
                style:
                    AppTextStyles.boldSmall.copyWith(color: AppColors.yellow)),
          ]),
          const SizedBox(height: 14),
          ...widget.roundTripFare.legs.asMap().entries.map((entry) {
            final idx = entry.key;
            final leg = entry.value;
            final isExpanded = _expandedLeg == idx;
            return _LegCard(
              leg: leg,
              isExpanded: isExpanded,
              onToggle: () =>
                  setState(() => _expandedLeg = isExpanded ? null : idx),
            );
          }),
          const SizedBox(height: 8),
          const Divider(color: Colors.white24),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("GRAND TOTAL",
                      style: AppTextStyles.labelSmall
                          .copyWith(color: Colors.white70, letterSpacing: 1)),
                  Text(
                    "${widget.roundTripFare.legs.length} trips combined",
                    style:
                        GoogleFonts.inter(fontSize: 10, color: Colors.white38),
                  ),
                ],
              ),
              Text(
                "₱${widget.roundTripFare.grandTotal.toStringAsFixed(0)}",
                style: AppTextStyles.heading3.copyWith(color: AppColors.yellow),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegCard extends StatelessWidget {
  final TripLegFare leg;
  final bool isExpanded;
  final VoidCallback onToggle;

  const _LegCard({
    required this.leg,
    required this.isExpanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isExpanded
              ? AppColors.yellow.withOpacity(0.12)
              : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                isExpanded ? AppColors.yellow.withOpacity(0.5) : Colors.white12,
            width: 1,
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: leg.isReturn
                          ? Colors.blue.withOpacity(0.25)
                          : AppColors.yellow.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      leg.label,
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: leg.isReturn
                            ? Colors.lightBlueAccent
                            : AppColors.yellow,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${leg.fromName} → ${leg.toName}',
                      style: GoogleFonts.inter(
                          fontSize: 11, color: Colors.white70),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    "₱${leg.fare.total.toStringAsFixed(0)}",
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.white),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: Colors.white38,
                    size: 18,
                  ),
                ],
              ),
            ),
            if (isExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  children: [
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 10),
                    _detailRow("Distance",
                        "${leg.fare.rawDistanceKm.toStringAsFixed(2)} km → ${leg.fare.ceiledKm} km"),
                    _detailRow("Base fare (first 3 km)",
                        "₱${leg.fare.baseFare.toStringAsFixed(0)}"),
                    if (leg.fare.extraSlots > 0)
                      _detailRow("+₱5 × ${leg.fare.extraSlots} extra slot(s)",
                          "₱${(leg.fare.extraSlots * 5).toStringAsFixed(0)}"),
                    _detailRow("Fare per pax",
                        "₱${leg.fare.farePerPax.toStringAsFixed(0)}"),
                    _detailRow("× ${leg.fare.passengers} pax",
                        "₱${leg.fare.subtotal.toStringAsFixed(0)}"),
                    _detailRow("Driver booking fee",
                        "₱${leg.fare.driverBookingFee.toStringAsFixed(0)}"),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text("Trip Total",
                            style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.yellow)),
                        Text("₱${leg.fare.total.toStringAsFixed(0)}",
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.yellow)),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
                child: Text(label,
                    style: GoogleFonts.inter(
                        fontSize: 11, color: Colors.white38))),
            Text(value,
                style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70)),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// BOOKRIDE PASS PAGE
// ─────────────────────────────────────────────────────────────────────────────

class BookRidePassPage extends StatefulWidget {
  const BookRidePassPage({super.key});

  @override
  State<BookRidePassPage> createState() => _BookRidePassPageState();
}

class _BookRidePassPageState extends State<BookRidePassPage>
    with SingleTickerProviderStateMixin {
  String _displayName = '';
  bool _loadingUser = true;

  TripType _tripType = TripType.oneWay;
  int _passengers = 1;
  PhotonPlace? _originPlace;
  PhotonPlace? _destPlace;

  final List<PhotonPlace?> _extraStops = [];
  static const int _maxExtraStops = 5;

  FareBreakdown? _fare;
  RoundTripFare? _roundTripFare;

  bool _isBooking = false;

  final TextEditingController _landmarkController = TextEditingController();

  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 650));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.07), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
    _fetchCurrentUser();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _landmarkController.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentUser() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        setState(() {
          _displayName = 'Guest';
          _loadingUser = false;
        });
        return;
      }
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      String name = '';
      if (doc.exists) {
        final data = doc.data()!;
        name = data['fullName'] ??
            data['full_name'] ??
            data['name'] ??
            data['displayName'] ??
            '';
      }
      if (name.isEmpty) {
        name = user.displayName ?? user.email?.split('@').first ?? 'User';
      }
      setState(() {
        _displayName = name;
        _loadingUser = false;
      });
    } catch (_) {
      setState(() {
        _displayName = 'User';
        _loadingUser = false;
      });
    }
  }

  List<PhotonPlace?> get _allStops =>
      [_originPlace, _destPlace, ..._extraStops];

  void _computeFare() {
    if (_originPlace == null || _destPlace == null) {
      setState(() {
        _fare = null;
        _roundTripFare = null;
      });
      return;
    }

    if (_tripType == TripType.oneWay) {
      final dist = FareCalculator.haversineKm(
        _originPlace!.lat,
        _originPlace!.lng,
        _destPlace!.lat,
        _destPlace!.lng,
      );
      setState(() {
        _fare =
            FareCalculator.calculate(distanceKm: dist, passengers: _passengers);
        _roundTripFare = null;
      });
    } else {
      final stops = <PhotonPlace>[_originPlace!, _destPlace!];
      for (final s in _extraStops) {
        if (s != null) stops.add(s);
      }
      setState(() {
        _fare = null;
        _roundTripFare = FareCalculator.calculateRoundTrip(
            stops: stops, passengers: _passengers);
      });
    }
  }

  void _onTripTypeChanged(TripType type) {
    setState(() {
      _tripType = type;
      if (type == TripType.oneWay) _extraStops.clear();
      _fare = null;
      _roundTripFare = null;
    });
    _computeFare();
  }

  void _addExtraStop() {
    if (_extraStops.length < _maxExtraStops) {
      setState(() => _extraStops.add(null));
    }
  }

  void _removeExtraStop(int index) {
    setState(() => _extraStops.removeAt(index));
    _computeFare();
  }

  void _increment() {
    HapticFeedback.lightImpact();
    if (_passengers < 6) {
      setState(() => _passengers++);
      _computeFare();
    }
  }

  void _decrement() {
    HapticFeedback.lightImpact();
    if (_passengers > 1) {
      setState(() => _passengers--);
      _computeFare();
    }
  }

  double get _totalFare {
    if (_tripType == TripType.oneWay) return _fare?.total ?? 0;
    return _roundTripFare?.grandTotal ?? 0;
  }

  bool get _canBook =>
      _originPlace != null &&
      _destPlace != null &&
      !_isBooking &&
      (_tripType == TripType.oneWay ? _fare != null : _roundTripFare != null);

  Future<void> _submitBooking() async {
    if (!_canBook) return;

    FocusScope.of(context).unfocus();
    await Future.delayed(const Duration(milliseconds: 200));

    setState(() => _isBooking = true);
    HapticFeedback.mediumImpact();

    try {
      final additionalStops = _extraStops.whereType<PhotonPlace>().toList();
      final bookingId = await BookingService.createBooking(
        passengerName: _displayName,
        origin: _originPlace!,
        destination: _destPlace!,
        landmark: _landmarkController.text.trim(),
        passengers: _passengers,
        fare: _fare ??
            (_roundTripFare!.legs.isNotEmpty
                ? _roundTripFare!.legs.first.fare
                : FareCalculator.calculate(
                    distanceKm: 0, passengers: _passengers)),
        tripType: _tripType,
        additionalStops: additionalStops.isEmpty ? null : additionalStops,
        roundTripFare: _roundTripFare,
      );
      if (!mounted) return;
      await BookingWaitingSheet.show(context, bookingId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Booking failed. Please try again.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBooking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Column(
              children: [
                _topBar(context),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 20),
                        _greeting(),
                        const SizedBox(height: 16),
                        _TripTypeToggle(
                          selected: _tripType,
                          onChanged: _onTripTypeChanged,
                        ),
                        const SizedBox(height: 16),
                        _bookingCard(),
                        if (_tripType == TripType.oneWay && _fare != null) ...[
                          const SizedBox(height: 20),
                          _FareSummaryCard(fare: _fare!),
                        ],
                        if (_tripType == TripType.roundTrip &&
                            _roundTripFare != null) ...[
                          const SizedBox(height: 20),
                          _RoundTripFareSummaryCard(
                              roundTripFare: _roundTripFare!),
                        ],
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
                _bookNowButton(),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(children: [
        AnimatedTapWidget(
          onTap: () => Navigator.maybePop(context),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: AppColors.lightGrey,
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.arrow_back_ios_new_rounded,
                size: 18, color: AppColors.black),
          ),
        ),
        const SizedBox(width: 12),
        Text("Book a Ride", style: AppTextStyles.heading3),
        const Spacer(),
        AnimatedTapWidget(
          onTap: () {},
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.yellow, width: 2.5),
              color: AppColors.lightGrey,
            ),
            child: ClipOval(
              child: Image.asset('assets/user_avatar.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.person,
                      size: 24, color: AppColors.greyText)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _greeting() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _loadingUser
            ? Container(
                width: 180,
                height: 32,
                decoration: BoxDecoration(
                    color: AppColors.lightGrey,
                    borderRadius: BorderRadius.circular(8)))
            : Text("Hi, $_displayName! 👋", style: AppTextStyles.heading1),
        const SizedBox(height: 4),
        Text("Ready for your next ride?", style: AppTextStyles.subtext),
      ],
    );
  }

  Widget _bookingCard() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.yellow, width: 2),
        boxShadow: [
          BoxShadow(
              color: AppColors.yellow.withOpacity(0.18),
              blurRadius: 22,
              offset: const Offset(0, 6))
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _locationSection(),
          const SizedBox(height: 16),
          if (_tripType == TripType.roundTrip &&
              _extraStops.length < _maxExtraStops) ...[
            AnimatedTapWidget(
              onTap: _addExtraStop,
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.yellow.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: AppColors.yellow.withOpacity(0.6), width: 1.5),
                    ),
                    child: const Icon(Icons.add_rounded,
                        size: 16, color: AppColors.black),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    "Add another destination",
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "(${_extraStops.length + 1}/6)",
                    style: AppTextStyles.subtext.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (_tripType == TripType.roundTrip) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
                border:
                    Border.all(color: Colors.blue.withOpacity(0.25), width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.loop_rounded,
                      size: 13, color: Colors.blueAccent),
                  const SizedBox(width: 6),
                  Text(
                    "Returns to your origin after the last stop",
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: Colors.blueAccent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(children: [
            Text("LANDMARK / NOTES FOR DRIVER",
                style: AppTextStyles.labelSmall),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.yellow.withOpacity(0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text("Helps driver find you faster",
                  style: AppTextStyles.labelSmall.copyWith(
                      color: const Color(0xFFB8860B),
                      fontSize: 9,
                      letterSpacing: 0.4)),
            ),
          ]),
          const SizedBox(height: 8),
          _LandmarkField(controller: _landmarkController),
          const SizedBox(height: 16),
          const Divider(color: AppColors.divider, thickness: 1),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Passengers", style: AppTextStyles.labelSmall),
                  const SizedBox(height: 8),
                  Row(children: [
                    _CounterButton(icon: Icons.remove, onTap: _decrement),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child:
                          Text("$_passengers", style: AppTextStyles.cardTitle),
                    ),
                    _CounterButton(icon: Icons.add, onTap: _increment),
                  ]),
                ],
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text("PAYMENT", style: AppTextStyles.labelSmall),
                  const SizedBox(height: 8),
                  AnimatedTapWidget(
                    onTap: () {},
                    child: Row(children: [
                      const Icon(Icons.account_balance_wallet_rounded,
                          size: 18, color: AppColors.black),
                      const SizedBox(width: 6),
                      Text("Cash", style: AppTextStyles.cardTitle),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _locationSection() {
    final int totalDests = 1 + _extraStops.length;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            const YellowIconBubble(icon: Icons.gps_fixed_rounded),
            DashedVerticalLine(height: 52.0 + (totalDests - 1) * 68.0),
            const YellowIconBubble(icon: Icons.location_on_rounded),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("YOUR LOCATION", style: AppTextStyles.labelSmall),
              const SizedBox(height: 4),
              _LocationField(
                hint: "Search destination in Panabo City…",
                initialPlace: _originPlace,
                onPlaceSelected: (p) {
                  setState(() => _originPlace = p);
                  _computeFare();
                },
              ),
              const SizedBox(height: 22),
              Text("DESTINATION 1", style: AppTextStyles.labelSmall),
              const SizedBox(height: 4),
              _LocationField(
                hint: "Search destination in Panabo City…",
                initialPlace: _destPlace,
                onPlaceSelected: (p) {
                  setState(() => _destPlace = p);
                  _computeFare();
                },
              ),
              ..._extraStops.asMap().entries.map((entry) {
                final idx = entry.key;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Text("DESTINATION ${idx + 2}",
                            style: AppTextStyles.labelSmall),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => _removeExtraStop(idx),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(Icons.close_rounded,
                                size: 14, color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _LocationField(
                      hint: "Search stop ${idx + 2}…",
                      initialPlace: entry.value,
                      onPlaceSelected: (p) {
                        setState(() => _extraStops[idx] = p);
                        _computeFare();
                      },
                    ),
                  ],
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bookNowButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: AnimatedTapWidget(
        onTap: _canBook ? _submitBooking : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            color: _canBook ? AppColors.black : AppColors.greyText,
            borderRadius: BorderRadius.circular(18),
            boxShadow: _canBook
                ? [
                    BoxShadow(
                        color: AppColors.black.withOpacity(0.22),
                        blurRadius: 16,
                        offset: const Offset(0, 6))
                  ]
                : [],
          ),
          child: _isBooking
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        color: AppColors.white, strokeWidth: 2.5),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _tripType == TripType.roundTrip
                          ? Icons.loop_rounded
                          : Icons.bolt_rounded,
                      color: AppColors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _canBook
                          ? "Book Now  •  ₱${_totalFare.toStringAsFixed(0)}"
                          : "Set your location & destination",
                      style: AppTextStyles.buttonText,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
