import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class FareMatrixScreen extends StatefulWidget {
  const FareMatrixScreen({super.key});

  @override
  State<FareMatrixScreen> createState() => _FareMatrixScreenState();
}

class _FareMatrixScreenState extends State<FareMatrixScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  static const Color yellow = Color(0xFFFEBA17);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF272727);

  final List<Map<String, String>> fareData = const [
    {
      'gasoline': 'PHP 20.00 - 29.99',
      'regular': 'PHP 10.00',
      'discount': 'PHP 8.00'
    },
    {
      'gasoline': 'PHP 30.00 - 39.99',
      'regular': 'PHP 12.00',
      'discount': 'PHP 10.00'
    },
    {
      'gasoline': 'PHP 40.00 - 49.99',
      'regular': 'PHP 13.00',
      'discount': 'PHP 11.00'
    },
    {
      'gasoline': 'PHP 50.00 - 59.99',
      'regular': 'PHP 14.00',
      'discount': 'PHP 12.00'
    },
    {
      'gasoline': 'PHP 60.00 - 69.99',
      'regular': 'PHP 15.00',
      'discount': 'PHP 13.00'
    },
    {
      'gasoline': 'PHP 70.00 - 79.99',
      'regular': 'PHP 16.00',
      'discount': 'PHP 14.00'
    },
    {
      'gasoline': 'PHP 80.00 - 89.99',
      'regular': 'PHP 17.00',
      'discount': 'PHP 15.00'
    },
    {
      'gasoline': 'PHP 90.00 - 99.99',
      'regular': 'PHP 18.00',
      'discount': 'PHP 16.00'
    },
    {
      'gasoline': 'PHP 100.00 AND UP',
      'regular': 'PHP 20.00',
      'discount': 'PHP 18.00'
    },
  ];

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
      begin: const Offset(0, 0.08),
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Map background
          Positioned.fill(
            child: Image.asset(
              'assets/gmaps_sample_bg.png',
              fit: BoxFit.cover,
            ),
          ),
          // Overlay for readability
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.15),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [

                // App Bar
                ClipRRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      color: Colors.white.withOpacity(0.7),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          _AnimatedBackButton(
                            onTap: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Fare Matrix',
                            style: GoogleFonts.poppins(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: black,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Card
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: SlideTransition(
                        position: _slideAnimation,
                        child: Container(
                          decoration: BoxDecoration(
                            color: white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: yellow,
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.12),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              // Header
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.fromLTRB(
                                    20, 20, 20, 14),
                                decoration: const BoxDecoration(
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.circular(18),
                                    topRight: Radius.circular(18),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      'Latest Fare Matrix',
                                      style: GoogleFonts.poppins(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: black,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "Based on Panabo City's Ordinance No. 43-2025",
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w400,
                                        color: black.withOpacity(0.55),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Table Header
                              Container(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 16),
                                padding: const EdgeInsets.symmetric(
                                    vertical: 8, horizontal: 8),
                                decoration: BoxDecoration(
                                  color: yellow.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 4,
                                      child: Text(
                                        'Gasoline Price\nper Liter',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.poppins(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: black,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 3,
                                      child: Text(
                                        'Regular Fare',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.poppins(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: black,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 4,
                                      child: Text(
                                        'Student / Senior\nCitizen Person\nwith Disability',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.poppins(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: black,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              // Table Rows
                              Expanded(
                                child: ListView.builder(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16),
                                  physics:
                                      const BouncingScrollPhysics(),
                                  itemCount: fareData.length,
                                  itemBuilder: (context, index) {
                                    final item = fareData[index];
                                    final isEven = index % 2 == 0;
                                    return _FareRow(
                                      gasoline: item['gasoline']!,
                                      regular: item['regular']!,
                                      discount: item['discount']!,
                                      isEven: isEven,
                                      index: index,
                                    );
                                  },
                                ),
                              ),
                              // Footer note
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    20, 10, 20, 18),
                                child: Text(
                                  'THE ABOVE RATES ARE THE SPECIFIED FARE RATES WITHIN THE FIRST THREE (3) KILOMETERS FROM THE CITY MUSEUM',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.inter(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w500,
                                    color: black.withOpacity(0.6),
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ],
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

class _FareRow extends StatefulWidget {
  final String gasoline;
  final String regular;
  final String discount;
  final bool isEven;
  final int index;

  const _FareRow({
    required this.gasoline,
    required this.regular,
    required this.discount,
    required this.isEven,
    required this.index,
  });

  @override
  State<_FareRow> createState() => _FareRowState();
}

class _FareRowState extends State<_FareRow>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  static const Color yellow = Color(0xFFFEBA17);
  static const Color black = Color(0xFF272727);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0.05, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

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
          margin: const EdgeInsets.only(bottom: 2),
          padding:
              const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          decoration: BoxDecoration(
            color: widget.isEven
                ? yellow.withOpacity(0.07)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 4,
                child: Text(
                  widget.gasoline,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w400,
                    color: black,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  widget.regular,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: black,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  widget.discount,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    _scale = Tween<double>(begin: 1.0, end: 0.88).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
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
          child: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 16,
            color: Color(0xFF272727),
          ),
        ),
      ),
    );
  }
}
