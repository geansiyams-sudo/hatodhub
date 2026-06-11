import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'loginnew.dart';

// ─── Brand tokens ──────────────────────────────────────────────────────────
const kYellow = Color(0xFFFEBA17);
const kBlack = Color(0xFF272727);
const kWhite = Color(0xFFFFFFFF);
const kLightGray = Color(0xFFAAAAAA);
const kCardBg = Color(0xFFF9F9F9);
const kBorder = Color(0xFFE0E0E0);

// ─── Text styles ──────────────────────────────────────────────────────────
TextStyle poppins({
  double size = 14,
  FontWeight weight = FontWeight.normal,
  Color color = kBlack,
}) =>
    GoogleFonts.poppins(fontSize: size, fontWeight: weight, color: color);

TextStyle inter({
  double size = 13,
  FontWeight weight = FontWeight.normal,
  Color color = kBlack,
}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color);

// ═══════════════════════════════════════════════════════════════════════════
class RegisterNewPage extends StatefulWidget {
  const RegisterNewPage({super.key});

  @override
  State<RegisterNewPage> createState() => _RegisterNewPageState();
}

class _RegisterNewPageState extends State<RegisterNewPage> {
  // Controllers
  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _passwordVisible = false;
  bool _agreedToTerms = false;
  String _accountType = 'Passenger';
  bool _isLoading = false;

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  // ── Register function ─────────────────────────────────────────────────
  Future<void> _register() async {
    final fullName = _fullNameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    // Basic validation
    if (fullName.isEmpty ||
        phone.isEmpty ||
        email.isEmpty ||
        password.isEmpty) {
      _showSnackbar('Please fill in all fields.', isError: true);
      return;
    }

    if (password.length < 6) {
      _showSnackbar('Password must be at least 6 characters.', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Create user with Firebase Auth
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);

      final uid = credential.user!.uid;

      // Save user data to Firestore
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'uid': uid,
        'fullName': fullName,
        'phone': phone,
        'email': email,
        'accountType': _accountType,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      // Show success message
      _showSnackbar('Account created successfully! Please log in.');

      // Wait a moment then navigate to login page
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginNewPage()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      String message = 'Registration failed. Please try again.';
      if (e.code == 'email-already-in-use') {
        message = 'This email is already registered.';
      } else if (e.code == 'invalid-email') {
        message = 'Please enter a valid email address.';
      } else if (e.code == 'weak-password') {
        message = 'Password is too weak.';
      }
      _showSnackbar(message, isError: true);
    } catch (e) {
      _showSnackbar('Something went wrong. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackbar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: inter(size: 13, color: kWhite)),
        backgroundColor: isError ? Colors.redAccent : Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ── Reusable input field ─────────────────────────────────────────────────
  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscure = false,
    Widget? suffix,
  }) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: kWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Icon(icon, size: 18, color: kLightGray),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscure,
              keyboardType: keyboardType,
              style: inter(size: 13, color: kBlack),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: inter(size: 13, color: kLightGray),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
          if (suffix != null) ...[suffix, const SizedBox(width: 8)],
        ],
      ),
    );
  }

  // ── Section card ─────────────────────────────────────────────────────────
  Widget _buildCard({required String label, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style:
                    poppins(size: 11, weight: FontWeight.w700, color: kYellow)),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  // ── Field row inside card ────────────────────────────────────────────────
  Widget _buildLabeledField({
    required String label,
    required Widget field,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: inter(size: 12, weight: FontWeight.w500, color: kBlack)),
        const SizedBox(height: 6),
        field,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kWhite,
      body: Column(
        children: [
          // ── Top navbar ────────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: kWhite,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.07),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: kBlack.withOpacity(0.06),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.arrow_back_ios_new_rounded,
                            size: 16, color: kBlack),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SvgPicture.asset(
                      'assets/HatodHubonly.svg',
                      height: 28,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Scrollable body ───────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Logo
                  SvgPicture.asset(
                    'assets/hatodhub-sidecarlogo.svg',
                    height: 90,
                  ),
                  const SizedBox(height: 16),

                  // Join HatodHub title
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: 'Hatod',
                          style: poppins(
                              size: 28,
                              weight: FontWeight.w800,
                              color: kYellow),
                        ),
                        TextSpan(
                          text: 'Hub',
                          style: poppins(
                              size: 28, weight: FontWeight.w800, color: kBlack),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Start your journey with the community.',
                    style: inter(size: 13, color: kLightGray),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 24),

                  // ── Card 1: Personal Details ──────────────────────────
                  _buildCard(
                    label: 'PERSONAL DETAILS',
                    children: [
                      _buildLabeledField(
                        label: 'Full Name',
                        field: _buildField(
                          controller: _fullNameCtrl,
                          hint: 'e.g. Juan Dela Cruz',
                          icon: Icons.person_outline_rounded,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildLabeledField(
                        label: 'Phone Number',
                        field: _buildField(
                          controller: _phoneCtrl,
                          hint: '+63 9XX XXX XXXX',
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Card 2: Security ──────────────────────────────────
                  _buildCard(
                    label: 'SECURITY',
                    children: [
                      _buildLabeledField(
                        label: 'Email Address',
                        field: _buildField(
                          controller: _emailCtrl,
                          hint: 'example@email.com',
                          icon: Icons.mail_outline_rounded,
                          keyboardType: TextInputType.emailAddress,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _buildLabeledField(
                        label: 'Password',
                        field: _buildField(
                          controller: _passwordCtrl,
                          hint: 'Create a password',
                          icon: Icons.lock_outline_rounded,
                          obscure: !_passwordVisible,
                          suffix: GestureDetector(
                            onTap: () => setState(
                                () => _passwordVisible = !_passwordVisible),
                            child: Icon(
                              _passwordVisible
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                              color: kLightGray,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Card 3: Account Type ──────────────────────────────
                  _buildCard(
                    label: 'ACCOUNT TYPE',
                    children: [
                      Text('Joining as',
                          style: inter(
                              size: 12,
                              weight: FontWeight.w500,
                              color: kBlack)),
                      const SizedBox(height: 6),
                      Container(
                        height: 50,
                        decoration: BoxDecoration(
                          color: kWhite,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: kBorder),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _accountType,
                            isExpanded: true,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded,
                                color: kLightGray),
                            style: inter(size: 13, color: kLightGray),
                            onChanged: (val) =>
                                setState(() => _accountType = val!),
                            items: ['Passenger', 'Driver']
                                .map((e) => DropdownMenuItem(
                                      value: e,
                                      child: Text(e,
                                          style: inter(
                                              size: 13, color: kLightGray)),
                                    ))
                                .toList(),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ── Terms checkbox ────────────────────────────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _agreedToTerms,
                          activeColor: kYellow,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4)),
                          onChanged: (val) =>
                              setState(() => _agreedToTerms = val!),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: RichText(
                          text: TextSpan(
                            style: inter(size: 12, color: kBlack),
                            children: [
                              const TextSpan(text: 'I agree to the '),
                              TextSpan(
                                text: 'Terms & Conditions',
                                style: inter(
                                    size: 12,
                                    color: kYellow,
                                    weight: FontWeight.w600),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {
                                    // TODO: open Terms page
                                  },
                              ),
                              const TextSpan(text: ' and '),
                              TextSpan(
                                text: 'Privacy Policy',
                                style: inter(
                                    size: 12,
                                    color: kYellow,
                                    weight: FontWeight.w600),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () {
                                    // TODO: open Privacy Policy page
                                  },
                              ),
                              const TextSpan(text: '.'),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),

                  // ── Create Account button ──────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed:
                          (_agreedToTerms && !_isLoading) ? _register : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kYellow,
                        disabledBackgroundColor: kYellow.withOpacity(0.5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: kWhite,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(
                              'Create Account',
                              style: poppins(
                                  size: 15,
                                  weight: FontWeight.w700,
                                  color: kWhite),
                            ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ── Or Continue With ──────────────────────────────────
                  Row(
                    children: [
                      const Expanded(child: Divider(color: kBorder)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text('Or Continue With',
                            style: inter(size: 12, color: kLightGray)),
                      ),
                      const Expanded(child: Divider(color: kBorder)),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // ── Google Sign-up button ─────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () {
                        // TODO: Google sign-up
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: kBorder),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SvgPicture.asset(
                            'assets/google_logo.svg',
                            height: 20,
                          ),
                          const SizedBox(width: 10),
                          Text('Continue with Google',
                              style: inter(
                                  size: 14,
                                  weight: FontWeight.w500,
                                  color: kBlack)),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
