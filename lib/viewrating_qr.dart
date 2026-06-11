// hatodhub/lib/screens/passenger/viewrating_qr.dart
// ─────────────────────────────────────────────────────────────────────────────
// UPDATED: After a successful QR scan the driver's UID is passed to
//          RatingSystemPage via `preselectedDriverId` so the driver is
//          auto-selected — no manual search needed.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hatodhub/utils/routes.dart';
import 'rating_system.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DESIGN TOKENS
// ─────────────────────────────────────────────────────────────────────────────

const _kYellow = Color(0xFFFEBA17);
const _kWhite = Color(0xFFFFFFFF);
const _kBlack = Color(0xFF272727);
const _kGreen = Color(0xFF4CAF50);
const _kRed = Color(0xFFE53935);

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
// VIEW RATING QR PAGE
// ─────────────────────────────────────────────────────────────────────────────

class ViewRatingQrPage extends StatefulWidget {
  final String userName;
  const ViewRatingQrPage({super.key, this.userName = ''});

  @override
  State<ViewRatingQrPage> createState() => _ViewRatingQrPageState();
}

class _ViewRatingQrPageState extends State<ViewRatingQrPage>
    with SingleTickerProviderStateMixin {
  // ── Scanner controller ────────────────────────────────────────────────────
  final MobileScannerController _scannerCtrl = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  // ── Page animation ────────────────────────────────────────────────────────
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  // ── State ─────────────────────────────────────────────────────────────────
  bool _isProcessing = false;
  bool _torchOn = false;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _scannerCtrl.dispose();
    super.dispose();
  }

  // ── QR detected ───────────────────────────────────────────────────────────

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode == null || barcode.rawValue == null) return;

    final scannedValue = barcode.rawValue!;
    setState(() => _isProcessing = true);
    HapticFeedback.mediumImpact();

    // Stop scanner while processing
    await _scannerCtrl.stop();

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(scannedValue)
          .get();

      if (!mounted) return;

      if (doc.exists) {
        final data = doc.data()!;
        final accountType = data['accountType'] ?? '';

        if (accountType == 'Driver') {
          // ✅ Valid driver — navigate to RatingSystemPage with preselectedDriverId
          // RatingSystemPage will auto-fetch and select this driver immediately.
          await Navigator.push(
            context,
            smoothRoute(
              RatingSystemPage(
                userName: widget.userName,
                preselectedDriverId: scannedValue, // ← driver UID passed here
              ),
            ),
          );

          // Restart scanner after returning from rating page
          if (mounted) {
            setState(() => _isProcessing = false);
            await _scannerCtrl.start();
          }
        } else {
          // QR found but not a driver account
          _showResultSnackbar(
            message: 'This QR code is not linked to a driver account.',
            isError: true,
          );
          setState(() => _isProcessing = false);
          await _scannerCtrl.start();
        }
      } else {
        // UID not found in Firestore
        _showResultSnackbar(
          message: 'Driver not found. Please try again.',
          isError: true,
        );
        setState(() => _isProcessing = false);
        await _scannerCtrl.start();
      }
    } catch (e) {
      debugPrint('QR lookup error: $e');
      if (!mounted) return;
      _showResultSnackbar(
        message: 'Something went wrong. Please try again.',
        isError: true,
      );
      setState(() => _isProcessing = false);
      await _scannerCtrl.start();
    }
  }

  void _showResultSnackbar({
    required String message,
    required bool isError,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_rounded,
              color: _kWhite,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: _inter(color: _kWhite, size: 13)),
            ),
          ],
        ),
        backgroundColor: isError ? _kRed : _kGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBlack,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: Stack(
            children: [
              // ── Full-screen camera feed ─────────────────────────────────
              MobileScanner(
                controller: _scannerCtrl,
                onDetect: _onDetect,
              ),

              // ── Dark overlay with cutout ────────────────────────────────
              const _ScanOverlay(),

              // ── Top bar + bottom panel ───────────────────────────────────
              SafeArea(
                child: Column(
                  children: [
                    _topBar(context),
                    const Spacer(),
                    _bottomPanel(),
                  ],
                ),
              ),

              // ── Processing overlay ──────────────────────────────────────
              if (_isProcessing)
                Container(
                  color: _kBlack.withOpacity(0.55),
                  child: const Center(
                    child: CircularProgressIndicator(
                      color: _kYellow,
                      strokeWidth: 3,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── TOP BAR ───────────────────────────────────────────────────────────────

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back button
          AnimatedTapWidget(
            onTap: () => Navigator.maybePop(context),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _kWhite.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kWhite.withOpacity(0.25), width: 1),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded,
                  size: 18, color: _kWhite),
            ),
          ),

          Text(
            'Scan QR Code',
            style: _poppins(size: 17, weight: FontWeight.bold, color: _kWhite),
          ),

          // Torch toggle
          AnimatedTapWidget(
            onTap: () {
              HapticFeedback.selectionClick();
              _scannerCtrl.toggleTorch();
              setState(() => _torchOn = !_torchOn);
            },
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _torchOn
                    ? _kYellow.withOpacity(0.9)
                    : _kWhite.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _torchOn ? _kYellow : _kWhite.withOpacity(0.25),
                  width: 1,
                ),
              ),
              child: Icon(
                _torchOn
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_off_rounded,
                size: 20,
                color: _torchOn ? _kBlack : _kWhite,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── BOTTOM PANEL ──────────────────────────────────────────────────────────

  Widget _bottomPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 36),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: _kWhite.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kWhite.withOpacity(0.2), width: 1),
        backgroundBlendMode: BlendMode.overlay,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _kYellow,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _kYellow.withOpacity(0.4),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.qr_code_scanner_rounded,
              color: _kWhite,
              size: 24,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Point at driver\'s QR code',
            style: _poppins(size: 15, weight: FontWeight.bold, color: _kWhite),
          ),
          const SizedBox(height: 6),
          Text(
            'Align the QR code within the frame above to scan and rate your driver.',
            style: _inter(size: 12, color: _kWhite.withOpacity(0.7)),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SCAN OVERLAY — dark surround with a transparent square cutout + corners
// ─────────────────────────────────────────────────────────────────────────────

class _ScanOverlay extends StatelessWidget {
  const _ScanOverlay();

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    const cutoutSize = 260.0;
    final cutoutTop = (size.height - cutoutSize) / 2 - 40;

    return Stack(
      children: [
        CustomPaint(
          size: Size(size.width, size.height),
          painter: _OverlayPainter(
            cutoutRect: Rect.fromLTWH(
              (size.width - cutoutSize) / 2,
              cutoutTop,
              cutoutSize,
              cutoutSize,
            ),
          ),
        ),
        Positioned(
          left: (size.width - cutoutSize) / 2,
          top: cutoutTop,
          child: _corners(cutoutSize),
        ),
      ],
    );
  }

  Widget _corners(double size) {
    const bLen = 28.0;
    const bThick = 4.0;
    const bRadius = 6.0;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            child: _Bracket(
                top: true,
                left: true,
                len: bLen,
                thick: bThick,
                radius: bRadius),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: _Bracket(
                top: true,
                left: false,
                len: bLen,
                thick: bThick,
                radius: bRadius),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            child: _Bracket(
                top: false,
                left: true,
                len: bLen,
                thick: bThick,
                radius: bRadius),
          ),
          Positioned(
            bottom: 0,
            right: 0,
            child: _Bracket(
                top: false,
                left: false,
                len: bLen,
                thick: bThick,
                radius: bRadius),
          ),
        ],
      ),
    );
  }
}

// ── Dark surround painter ──────────────────────────────────────────────────

class _OverlayPainter extends CustomPainter {
  final Rect cutoutRect;
  const _OverlayPainter({required this.cutoutRect});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withOpacity(0.62);
    final fullRect = Rect.fromLTWH(0, 0, size.width, size.height);
    final rrect =
        RRect.fromRectAndRadius(cutoutRect, const Radius.circular(16));
    final path = Path()
      ..addRect(fullRect)
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _OverlayPainter old) =>
      old.cutoutRect != cutoutRect;
}

// ── Corner bracket widget ──────────────────────────────────────────────────

class _Bracket extends StatelessWidget {
  final bool top;
  final bool left;
  final double len;
  final double thick;
  final double radius;

  const _Bracket({
    required this.top,
    required this.left,
    required this.len,
    required this.thick,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(len, len),
      painter:
          _BracketPainter(top: top, left: left, thick: thick, radius: radius),
    );
  }
}

class _BracketPainter extends CustomPainter {
  final bool top;
  final bool left;
  final double thick;
  final double radius;

  const _BracketPainter({
    required this.top,
    required this.left,
    required this.thick,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _kYellow
      ..strokeWidth = thick
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final w = size.width;
    final h = size.height;
    final path = Path();

    if (top && left) {
      path.moveTo(0, h);
      path.lineTo(0, radius);
      path.arcToPoint(Offset(radius, 0),
          radius: Radius.circular(radius), clockwise: true);
      path.lineTo(w, 0);
    } else if (top && !left) {
      path.moveTo(0, 0);
      path.lineTo(w - radius, 0);
      path.arcToPoint(Offset(w, radius),
          radius: Radius.circular(radius), clockwise: true);
      path.lineTo(w, h);
    } else if (!top && left) {
      path.moveTo(0, 0);
      path.lineTo(0, h - radius);
      path.arcToPoint(Offset(radius, h),
          radius: Radius.circular(radius), clockwise: false);
      path.lineTo(w, h);
    } else {
      path.moveTo(0, h);
      path.lineTo(w - radius, h);
      path.arcToPoint(Offset(w, h - radius),
          radius: Radius.circular(radius), clockwise: false);
      path.lineTo(w, 0);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}
