import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'landingpage.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late AnimationController _phaseController;
  late AnimationController _waveController;
  late AnimationController _fadeController;

  late Animation<double> _fadeIn;
  late Animation<double> _fadeOut;
  late Animation<double> _waveAnimation;

  int _currentPhase = 0;
  final bool _isAnimating = true;

  final List<String> _phases = [
    'assets/logo-phase1.svg',
    'assets/logo-phase2.svg',
    'assets/logo-phase3.svg',
    'assets/logo-phase4.svg',
  ];

  @override
  void initState() {
    super.initState();

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    _waveAnimation = CurvedAnimation(
      parent: _waveController,
      curve: Curves.linear,
    );

    _phaseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
          parent: _phaseController,
          curve: const Interval(0.0, 0.5, curve: Curves.easeIn)),
    );

    _fadeOut = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
          parent: _phaseController,
          curve: const Interval(0.5, 1.0, curve: Curves.easeOut)),
    );

    _startAnimation();
  }

  void _startAnimation() async {
    // Phase 1 shown immediately
    _phaseController.forward();
    await Future.delayed(const Duration(milliseconds: 700));

    for (int i = 1; i < _phases.length; i++) {
      if (!mounted) return;
      await Future.delayed(const Duration(milliseconds: 500));
      _phaseController.reset();
      setState(() {
        _currentPhase = i;
      });
      _phaseController.forward();
    }

    // After all phases, fade out and navigate
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;

    _fadeController.forward();
    await Future.delayed(const Duration(milliseconds: 500));

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const LandingPage(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  @override
  void dispose() {
    _phaseController.dispose();
    _waveController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: AnimatedBuilder(
        animation: Listenable.merge(
            [_waveAnimation, _phaseController, _fadeController]),
        builder: (context, child) {
          return FadeTransition(
            opacity:
                Tween<double>(begin: 1.0, end: 0.0).animate(_fadeController),
            child: Stack(
              children: [
                // Wavy background lines
                Positioned.fill(
                  child: CustomPaint(
                    painter: WavyLinesPainter(
                      progress: _waveAnimation.value,
                    ),
                  ),
                ),

                // Logo in center
                Center(
                  child: AnimatedOpacity(
                    opacity: _currentPhase == 0
                        ? _fadeIn.value
                        : (_currentPhase == _phases.length - 1
                            ? _fadeIn.value
                            : 1.0),
                    duration: const Duration(milliseconds: 300),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: SvgPicture.asset(
                        _phases[_currentPhase],
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class WavyLinesPainter extends CustomPainter {
  final double progress;

  WavyLinesPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFEBA17).withOpacity(0.18)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const lineCount = 10;
    const waveHeight = 28.0;
    const waveFrequency = 2.5;

    for (int i = 0; i < lineCount; i++) {
      final yBase = size.height * (i + 1) / (lineCount + 1);
      final path = Path();
      final phaseOffset = progress * 2 * 3.14159 + (i * 0.45);

      for (double x = 0; x <= size.width; x += 2) {
        final normalizedX = x / size.width;
        final y = yBase +
            waveHeight *
                _sin(normalizedX * waveFrequency * 2 * 3.14159 + phaseOffset);

        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      final opacity = 0.08 + (i % 3) * 0.05;
      canvas.drawPath(
        path,
        paint..color = const Color(0xFFFEBA17).withOpacity(opacity),
      );
    }
  }

  double _sin(double radians) {
    // Simple sin approximation using Dart math
    return _sinHelper(radians);
  }

  double _sinHelper(double x) {
    // Normalize x to [-pi, pi]
    const pi = 3.14159265358979;
    x = x % (2 * pi);
    if (x > pi) x -= 2 * pi;
    if (x < -pi) x += 2 * pi;

    // Taylor series for sin
    final x2 = x * x;
    return x * (1 - x2 / 6 * (1 - x2 / 20 * (1 - x2 / 42)));
  }

  @override
  bool shouldRepaint(WavyLinesPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
