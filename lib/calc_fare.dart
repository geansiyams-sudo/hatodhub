import 'dart:ui';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'fare_matrix.dart';
import 'package:hatodhub/utils/routes.dart';

// ─── Active fare config ───────────────────────────────────────────────────────
const double kCurrentGasPrice = 89.0;
const double kRegularFare = 17.0;
const double kDiscountedFare = 15.0;
// ─────────────────────────────────────────────────────────────────────────────

// ─── Colors ───────────────────────────────────────────────────────────────────
class _C {
  static const Color yellow = Color(0xFFFEBA17);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF272727);
  static const Color lightGrey = Color(0xFFF5F5F5);
  static const Color greyText = Color(0xFF9E9E9E);
  static const Color divider = Color(0xFFEEEEEE);
  static const Color yellowSoft = Color(0xFFFFF8E7);
}
// ─────────────────────────────────────────────────────────────────────────────

// ─── Place model (same as book_ride) ─────────────────────────────────────────
class _Place {
  final String name;
  final String address;
  final double lat;
  final double lng;

  const _Place({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  String get displayName => address.isNotEmpty ? '$name, $address' : name;
}
// ─────────────────────────────────────────────────────────────────────────────

// ─── Nominatim service (same logic as book_ride PhotonService) ────────────────
class _NominatimService {
  static const String _userAgent =
      'HatodHub/1.0 (gabihanmerantoneth@gmail.com)';

  // Bias center: Panabo City, Davao del Norte
  static const double _lat = 7.3081;
  static const double _lng = 125.6845;

  // Panabo City + surrounding Davao del Norte area only
  static const String _viewbox = '125.55,7.15,125.85,7.50';

  static Future<List<_Place>> search(String query) async {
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
      '&bounded=1'
      '&dedupe=1'
      '&featuretype=settlement'
      '&accept-language=en',
    );

    try {
      final res = await http.get(uri, headers: {
        'User-Agent': _userAgent,
        'Accept': 'application/json',
        'Accept-Language': 'en',
        'Referer': 'https://hatodhub.app',
      }).timeout(const Duration(seconds: 12));

      if (res.statusCode == 429 || res.statusCode != 200) return [];

      final List<dynamic> raw = jsonDecode(res.body) as List? ?? [];
      if (raw.isEmpty) return [];

      final results = <_Place>[];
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

        final parts = <String>[];
        final road = (address['road'] ?? '').toString().trim();
        if (road.isNotEmpty && road != name) parts.add(road);

        final suburb = (address['suburb'] ??
                address['neighbourhood'] ??
                address['quarter'] ??
                address['village'] ??
                address['hamlet'] ??
                '')
            .toString()
            .trim();
        if (suburb.isNotEmpty && suburb != name) parts.add(suburb);

        final city = (address['city'] ??
                address['town'] ??
                address['municipality'] ??
                '')
            .toString()
            .trim();
        if (city.isNotEmpty && city != name) parts.add(city);

        final province =
            (address['province'] ?? address['state'] ?? '').toString().trim();
        if (province.isNotEmpty) parts.add(province);

        results.add(_Place(
          name: name,
          address: parts.join(', '),
          lat: lat,
          lng: lng,
        ));
      }
      return results;
    } catch (e) {
      debugPrint('[Nominatim] Error: $e');
      return [];
    }
  }

  static Future<String?> reverseGeocode(double lat, double lng) async {
    final uri = Uri.parse(
      'https://nominatim.openstreetmap.org/reverse'
      '?lat=$lat&lon=$lng&format=jsonv2&addressdetails=1',
    );
    try {
      final res = await http.get(uri, headers: {
        'User-Agent': _userAgent,
        'Accept': 'application/json',
        'Accept-Language': 'en',
      }).timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      return data['display_name']?.toString();
    } catch (e) {
      debugPrint('[Nominatim] Reverse geocode error: $e');
      return null;
    }
  }
}
// ─────────────────────────────────────────────────────────────────────────────

// ─── Location field (same style as book_ride _LocationField) ─────────────────
class _LocationField extends StatefulWidget {
  final String hint;
  final _Place? initialPlace;
  final ValueChanged<_Place> onPlaceSelected;
  final bool isLoading;
  final VoidCallback? onGpsTap;

  const _LocationField({
    required this.hint,
    required this.onPlaceSelected,
    this.initialPlace,
    this.isLoading = false,
    this.onGpsTap,
  });

  @override
  State<_LocationField> createState() => _LocationFieldState();
}

class _LocationFieldState extends State<_LocationField> {
  late TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();
  final LayerLink _link = LayerLink();
  OverlayEntry? _overlay;
  List<_Place> _suggestions = [];
  bool _searching = false;
  Timer? _debounce;
  bool _selectingFromOverlay = false;

  static const Duration _debounceDuration = Duration(milliseconds: 600);

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialPlace?.displayName ?? '');
    _focus.addListener(() {
      if (!_focus.hasFocus && !_selectingFromOverlay) _removeOverlay();
    });
  }

  @override
  void didUpdateWidget(_LocationField old) {
    super.didUpdateWidget(old);
    // Sync text when GPS sets the value externally
    if (widget.initialPlace != old.initialPlace &&
        widget.initialPlace != null) {
      _ctrl.text = widget.initialPlace!.displayName;
    }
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
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(_debounceDuration, () async {
      if (!mounted) return;
      final results = await _NominatimService.search(value);
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _searching = false;
      });
      if (results.isNotEmpty) {
        _buildOverlay();
      } else {
        _buildEmptyOverlay(value.trim());
      }
    });
  }

  void _selectPlace(_Place place) {
    _selectingFromOverlay = false;
    _removeOverlay();
    _ctrl.text = place.displayName;
    _ctrl.selection =
        TextSelection.fromPosition(TextPosition(offset: _ctrl.text.length));
    _focus.unfocus();
    setState(() => _suggestions = []);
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
            color: _C.white,
            shadowColor: _C.black.withOpacity(0.12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: _C.divider, indent: 46),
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
                                color: _C.greyText, size: 20),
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
                                        color: _C.black,
                                      ),
                                    ),
                                    if (s.address.isNotEmpty)
                                      TextSpan(
                                        text: '\n${s.address}',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w400,
                                          color: _C.greyText,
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
            color: _C.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Icon(Icons.search_off_rounded,
                      color: _C.greyText.withOpacity(0.6), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No places found for "$query".\nTry a more specific name.',
                      style: GoogleFonts.inter(
                          fontSize: 12, color: _C.greyText, height: 1.5),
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
            style: GoogleFonts.inter(
                fontSize: 14, fontWeight: FontWeight.w300, color: _C.black),
            cursorColor: _C.yellow,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: _C.greyText),
              isDense: true,
              // right padding: room for loading/clear + optional GPS icon
              contentPadding: EdgeInsets.only(
                  bottom: 6, right: widget.onGpsTap != null ? 52 : 28),
              border: const UnderlineInputBorder(
                  borderSide: BorderSide(color: _C.divider)),
              enabledBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: _C.divider)),
              focusedBorder: const UnderlineInputBorder(
                  borderSide: BorderSide(color: _C.yellow, width: 2)),
            ),
          ),
          // ── Right-side icon cluster ──────────────────────────────────────
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Searching spinner / clear button
              if (_searching)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: _C.yellow),
                )
              else if (_ctrl.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _ctrl.clear();
                    _removeOverlay();
                    setState(() => _suggestions = []);
                  },
                  child: const Icon(Icons.close_rounded,
                      size: 16, color: _C.greyText),
                ),
              // GPS button (origin field only)
              if (widget.onGpsTap != null) ...[
                const SizedBox(width: 8),
                widget.isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: _C.yellow),
                      )
                    : GestureDetector(
                        onTap: widget.onGpsTap,
                        child: const Icon(Icons.my_location_rounded,
                            size: 18, color: _C.greyText),
                      ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
// ─────────────────────────────────────────────────────────────────────────────

class CalcFareScreen extends StatefulWidget {
  const CalcFareScreen({super.key});

  @override
  State<CalcFareScreen> createState() => _CalcFareScreenState();
}

class _CalcFareScreenState extends State<CalcFareScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  final TextEditingController _fareController = TextEditingController();

  bool _isDiscounted = false;
  bool _isLoadingOrigin = false;
  bool _isCalculating = false;

  _Place? _originPlace;
  _Place? _destPlace;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    ));
    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _fareController.dispose();
    super.dispose();
  }

  // ─── GPS ───────────────────────────────────────────────────────────────────
  Future<void> _fetchCurrentLocation() async {
    setState(() => _isLoadingOrigin = true);
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        _showSnack('Location permission is permanently denied.');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final label =
          await _NominatimService.reverseGeocode(pos.latitude, pos.longitude);

      setState(() {
        _originPlace = _Place(
          name: label ?? 'My Location',
          address:
              '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}',
          lat: pos.latitude,
          lng: pos.longitude,
        );
      });
    } catch (e) {
      _showSnack('Could not get location. Check GPS settings.');
      debugPrint('GPS error: $e');
    } finally {
      setState(() => _isLoadingOrigin = false);
    }
  }

  // ─── Calculate ─────────────────────────────────────────────────────────────
  Future<void> _calculate() async {
    FocusScope.of(context).unfocus();

    if (_originPlace == null || _destPlace == null) {
      _showSnack('Please fill in both location and destination.');
      return;
    }

    setState(() {
      _isCalculating = true;
      _fareController.clear();
    });

    try {
      final double distKm = _haversineKm(
        _originPlace!.lat,
        _originPlace!.lng,
        _destPlace!.lat,
        _destPlace!.lng,
      );

      double fare = _isDiscounted ? kDiscountedFare : kRegularFare;
      final int surchargeCount = (distKm / 3.0).floor();
      final double surcharge = surchargeCount * 5.0;
      fare += surcharge;

      setState(() {
        _fareController.text = 'PHP ${fare.toStringAsFixed(2)}'
            '  •  ${_isDiscounted ? "Discounted" : "Regular"}'
            '${surcharge > 0 ? "  •  +PHP ${surcharge.toStringAsFixed(0)} (${distKm.toStringAsFixed(1)}km)" : ""}';
      });
    } catch (e) {
      _showSnack('Something went wrong: ${e.toString()}');
    } finally {
      setState(() => _isCalculating = false);
    }
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  double _deg2rad(double d) => d * math.pi / 180.0;

  void _reset() {
    FocusScope.of(context).unfocus();
    setState(() {
      _originPlace = null;
      _destPlace = null;
      _fareController.clear();
      _isDiscounted = false;
    });
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.inter(fontSize: 13)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ─── Yellow icon bubble (same as book_ride) ─────────────────────────────────
  Widget _iconBubble(IconData icon) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
            color: _C.yellow, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: _C.black, size: 20),
      );

  // ─── Dashed vertical line ───────────────────────────────────────────────────
  Widget _dashedLine() => SizedBox(
        width: 38,
        height: 32,
        child: CustomPaint(painter: _DashPainter()),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: Image.asset('assets/gmaps_sample_bg.png', fit: BoxFit.cover),
          ),
          Positioned.fill(
            child: Container(color: Colors.black.withOpacity(0.15)),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── App Bar ──────────────────────────────────────────────────
                ClipRRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      color: Colors.white.withOpacity(0.7),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          _AnimatedBackButton(
                              onTap: () => Navigator.pop(context)),
                          const SizedBox(width: 12),
                          Text(
                            'Fare Calculator',
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: _C.black,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── Main Card ────────────────────────────────────────────────
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 16),
                      child: FadeTransition(
                        opacity: _fadeAnimation,
                        child: SlideTransition(
                          position: _slideAnimation,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
                            decoration: BoxDecoration(
                              color: _C.white,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.15),
                                  blurRadius: 24,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // ── Header ───────────────────────────────────
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: _C.black,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.calculate_rounded,
                                      color: Colors.white, size: 28),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'Fare Guide Calculator',
                                  style: GoogleFonts.poppins(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: _C.black,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: _C.yellow.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                        color: _C.yellow.withOpacity(0.4)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.local_gas_station_rounded,
                                          size: 13,
                                          color: _C.black.withOpacity(0.6)),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Gas: PHP ${kCurrentGasPrice.toStringAsFixed(0)}/L'
                                        '  ·  Base fare PHP ${kRegularFare.toStringAsFixed(0)}',
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: _C.black.withOpacity(0.6),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),

                                // ── Passenger toggle ─────────────────────────
                                _PassengerToggle(
                                  isDiscounted: _isDiscounted,
                                  onChanged: (val) =>
                                      setState(() => _isDiscounted = val),
                                ),
                                const SizedBox(height: 20),

                                // ── Location card (book_ride style) ──────────
                                Container(
                                  decoration: BoxDecoration(
                                    color: _C.white,
                                    borderRadius: BorderRadius.circular(20),
                                    border:
                                        Border.all(color: _C.yellow, width: 2),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _C.yellow.withOpacity(0.18),
                                        blurRadius: 22,
                                        offset: const Offset(0, 6),
                                      )
                                    ],
                                  ),
                                  padding: const EdgeInsets.all(18),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Icon column
                                      Column(
                                        children: [
                                          _iconBubble(Icons.gps_fixed_rounded),
                                          _dashedLine(),
                                          _iconBubble(
                                              Icons.location_on_rounded),
                                        ],
                                      ),
                                      const SizedBox(width: 14),
                                      // Fields column
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'YOUR LOCATION',
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: _C.greyText,
                                                letterSpacing: 0.8,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            _LocationField(
                                              hint:
                                                  'Search your location in Panabo City…',
                                              initialPlace: _originPlace,
                                              isLoading: _isLoadingOrigin,
                                              onGpsTap: _fetchCurrentLocation,
                                              onPlaceSelected: (p) => setState(
                                                  () => _originPlace = p),
                                            ),
                                            const SizedBox(height: 22),
                                            Text(
                                              'DESTINATION',
                                              style: GoogleFonts.inter(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: _C.greyText,
                                                letterSpacing: 0.8,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            _LocationField(
                                              hint:
                                                  'Search destination in Panabo City…',
                                              initialPlace: _destPlace,
                                              onPlaceSelected: (p) => setState(
                                                  () => _destPlace = p),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),

                                // ── Fare result ──────────────────────────────
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Fare (Estimated)',
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: _C.black.withOpacity(0.7),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _fareController,
                                      readOnly: true,
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: _C.black,
                                      ),
                                      decoration: InputDecoration(
                                        hintText:
                                            'Will appear after calculation',
                                        hintStyle: GoogleFonts.inter(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w400,
                                          color: _C.black.withOpacity(0.35),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 12),
                                        filled: true,
                                        fillColor: _C.lightGrey,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: BorderSide.none,
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: GestureDetector(
                                        onTap: () => Navigator.push(
                                            context,
                                            smoothRoute(
                                                const FareMatrixScreen())),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'View Latest Fare Matrix',
                                              style: GoogleFonts.inter(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w400,
                                                color:
                                                    _C.black.withOpacity(0.5),
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            Icon(Icons.info_outline_rounded,
                                                size: 11,
                                                color:
                                                    _C.black.withOpacity(0.4)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 28),

                                // ── Buttons ──────────────────────────────────
                                _isCalculating
                                    ? Container(
                                        height: 50,
                                        decoration: BoxDecoration(
                                          color: _C.black,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        alignment: Alignment.center,
                                        child: const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2.5,
                                          ),
                                        ),
                                      )
                                    : _AnimatedButton(
                                        label: 'Calculate',
                                        backgroundColor: _C.black,
                                        textColor: _C.white,
                                        onTap: _calculate,
                                      ),
                                const SizedBox(height: 12),
                                _AnimatedButton(
                                  label: 'Reset',
                                  backgroundColor: const Color(0xFFE0E0E0),
                                  textColor: _C.black.withOpacity(0.7),
                                  onTap: _reset,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Dashed line painter ──────────────────────────────────────────────────────
class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _C.yellow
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

// ─── Passenger Type Toggle ────────────────────────────────────────────────────
class _PassengerToggle extends StatelessWidget {
  final bool isDiscounted;
  final ValueChanged<bool> onChanged;

  const _PassengerToggle({required this.isDiscounted, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _C.lightGrey,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _tab('Regular', !isDiscounted, () => onChanged(false)),
          _tab('Senior / PWD / Student', isDiscounted, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _tab(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? _C.yellow : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _C.yellow.withOpacity(0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    )
                  ]
                : [],
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: selected ? _C.black : _C.greyText,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Animated button ──────────────────────────────────────────────────────────
class _AnimatedButton extends StatefulWidget {
  final String label;
  final Color backgroundColor, textColor;
  final VoidCallback onTap;

  const _AnimatedButton({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  State<_AnimatedButton> createState() => _AnimatedButtonState();
}

class _AnimatedButtonState extends State<_AnimatedButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween<double>(begin: 1.0, end: 0.96)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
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
        widget.onTap();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          height: 50,
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: widget.textColor,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Animated back button ─────────────────────────────────────────────────────
class _AnimatedBackButton extends StatefulWidget {
  final VoidCallback onTap;
  const _AnimatedBackButton({required this.onTap});

  @override
  State<_AnimatedBackButton> createState() => _AnimatedBackButtonState();
}

class _AnimatedBackButtonState extends State<_AnimatedBackButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween<double>(begin: 1.0, end: 0.88)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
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
        widget.onTap();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 16, color: Color(0xFF272727)),
        ),
      ),
    );
  }
}
