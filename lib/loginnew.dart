import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'registernew.dart';
import 'home_pass.dart';
import 'home_driver.dart';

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
class LoginNewPage extends StatefulWidget {
  const LoginNewPage({super.key});

  @override
  State<LoginNewPage> createState() => _LoginNewPageState();
}

class _LoginNewPageState extends State<LoginNewPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Email tab controllers
  final _emailCtrl = TextEditingController();
  final _emailPassCtrl = TextEditingController();
  bool _emailPassVisible = false;
  bool _emailKeepSignedIn = false;

  // Phone tab controllers
  final _phoneCtrl = TextEditingController();
  final _phonePassCtrl = TextEditingController();
  bool _phonePassVisible = false;
  bool _phoneKeepSignedIn = false;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailCtrl.dispose();
    _emailPassCtrl.dispose();
    _phoneCtrl.dispose();
    _phonePassCtrl.dispose();
    super.dispose();
  }

  // ── Login function ────────────────────────────────────────────────────────
  Future<void> _login() async {
    final isEmailTab = _tabController.index == 0;
    final email = _emailCtrl.text.trim();
    final password = _emailPassCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final phonePass = _phonePassCtrl.text.trim();

    // Validation
    if (isEmailTab) {
      if (email.isEmpty || password.isEmpty) {
        _showSnackbar('Please enter your email and password.', isError: true);
        return;
      }
    } else {
      if (phone.isEmpty || phonePass.isEmpty) {
        _showSnackbar('Please enter your phone number and password.',
            isError: true);
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      UserCredential credential;

      if (isEmailTab) {
        // Email/password login
        credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        // Phone login — look up email by phone number in Firestore
        final query = await FirebaseFirestore.instance
            .collection('users')
            .where('phone', isEqualTo: phone)
            .limit(1)
            .get();

        if (query.docs.isEmpty) {
          _showSnackbar('No account found with this phone number.',
              isError: true);
          setState(() => _isLoading = false);
          return;
        }

        final userEmail = query.docs.first.data()['email'] as String;
        credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: userEmail,
          password: phonePass,
        );
      }

      // Get account data from Firestore
      final uid = credential.user!.uid;
      final doc =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();

      if (!doc.exists) {
        _showSnackbar('Account data not found. Please register again.',
            isError: true);
        setState(() => _isLoading = false);
        return;
      }

      final data = doc.data()!;
      final accountType = data['accountType'] as String;

      // ── Fetch the user's name from Firestore ──────────────────────────────
      // Adjust the key below to match what you saved during registration
      // e.g. 'name', 'fullName', 'firstName', etc.
      final fullName = data['fullName'] as String? ?? 'User';
      final userName = fullName.split(' ').first;

      if (!mounted) return;

      // Navigate based on account type, passing userName to the home page
      if (accountType == 'Passenger') {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => HomePassPage(userName: userName),
          ),
          (route) => false,
        );
      } else if (accountType == 'Driver') {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => HomeDriverPage(userName: userName),
          ),
          (route) => false,
        );
      } else {
        _showSnackbar('Unknown account type. Please contact support.',
            isError: true);
      }
    } on FirebaseAuthException catch (e) {
      String message = 'Login failed. Please try again.';
      if (e.code == 'user-not-found') {
        message = 'No account found with this email.';
      } else if (e.code == 'wrong-password') {
        message = 'Incorrect password. Please try again.';
      } else if (e.code == 'invalid-email') {
        message = 'Please enter a valid email address.';
      } else if (e.code == 'too-many-requests') {
        message = 'Too many attempts. Please try again later.';
      } else if (e.code == 'invalid-credential') {
        message = 'Incorrect email or password.';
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

  // ── Labeled field ────────────────────────────────────────────────────────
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

  // ── Keep signed in + Forgot password row ────────────────────────────────
  Widget _buildRememberRow({
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: value,
                activeColor: kYellow,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
                onChanged: onChanged,
              ),
            ),
            const SizedBox(width: 8),
            Text('Keep me signed in', style: inter(size: 12, color: kBlack)),
          ],
        ),
        GestureDetector(
          onTap: () {
            // TODO: Forgot password flow
          },
          child: Text('Forgot Password?',
              style: inter(size: 12, weight: FontWeight.w600, color: kYellow)),
        ),
      ],
    );
  }

  // ── Email tab content ────────────────────────────────────────────────────
  Widget _buildEmailTab() {
    return Column(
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
            controller: _emailPassCtrl,
            hint: 'Enter your password',
            icon: Icons.lock_outline_rounded,
            obscure: !_emailPassVisible,
            suffix: GestureDetector(
              onTap: () =>
                  setState(() => _emailPassVisible = !_emailPassVisible),
              child: Icon(
                _emailPassVisible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: kLightGray,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildRememberRow(
          value: _emailKeepSignedIn,
          onChanged: (val) => setState(() => _emailKeepSignedIn = val!),
        ),
      ],
    );
  }

  // ── Phone tab content ────────────────────────────────────────────────────
  Widget _buildPhoneTab() {
    return Column(
      children: [
        _buildLabeledField(
          label: 'Phone Number',
          field: _buildField(
            controller: _phoneCtrl,
            hint: '+63 9XX XXX XXXX',
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
          ),
        ),
        const SizedBox(height: 14),
        _buildLabeledField(
          label: 'Password',
          field: _buildField(
            controller: _phonePassCtrl,
            hint: 'Enter your password',
            icon: Icons.lock_outline_rounded,
            obscure: !_phonePassVisible,
            suffix: GestureDetector(
              onTap: () =>
                  setState(() => _phonePassVisible = !_phonePassVisible),
              child: Icon(
                _phonePassVisible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
                color: kLightGray,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildRememberRow(
          value: _phoneKeepSignedIn,
          onChanged: (val) => setState(() => _phoneKeepSignedIn = val!),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F4),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: kWhite,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.07),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Logo
                    SvgPicture.asset(
                      'assets/hatodhub-sidecarlogo.svg',
                      height: 90,
                    ),
                    const SizedBox(height: 14),

                    // HatodHub title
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
                                size: 28,
                                weight: FontWeight.w800,
                                color: kBlack),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your local travel partner.',
                      style: inter(size: 13, color: kLightGray),
                    ),

                    const SizedBox(height: 22),

                    // Welcome Back
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Welcome Back',
                        style: poppins(
                            size: 20, weight: FontWeight.w700, color: kBlack),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Please enter your details to sign in.',
                        style: inter(size: 13, color: kLightGray),
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Tab Bar
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F0F0),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: TabBar(
                        controller: _tabController,
                        indicator: BoxDecoration(
                          color: kYellow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        indicatorSize: TabBarIndicatorSize.tab,
                        dividerColor: Colors.transparent,
                        labelStyle: inter(
                            size: 13, weight: FontWeight.w600, color: kWhite),
                        unselectedLabelStyle: inter(
                            size: 13,
                            weight: FontWeight.w500,
                            color: kLightGray),
                        tabs: const [
                          Tab(text: 'Email Address'),
                          Tab(text: 'Phone Number'),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Tab Views
                    SizedBox(
                      height: 230,
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildEmailTab(),
                          _buildPhoneTab(),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Sign In button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _login,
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
                                'Sign In  →',
                                style: poppins(
                                    size: 15,
                                    weight: FontWeight.w700,
                                    color: kWhite),
                              ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Or Sign In With
                    Row(
                      children: [
                        const Expanded(child: Divider(color: kBorder)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text('Or Sign In With',
                              style: inter(size: 12, color: kLightGray)),
                        ),
                        const Expanded(child: Divider(color: kBorder)),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Google Sign-in button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton(
                        onPressed: () {
                          // TODO: Google sign-in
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
                            Text('Sign in with Google',
                                style: inter(
                                    size: 14,
                                    weight: FontWeight.w500,
                                    color: kBlack)),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Join HatodHub
                    RichText(
                      text: TextSpan(
                        style: inter(size: 13, color: kBlack),
                        children: [
                          const TextSpan(text: "Don't have an account? "),
                          TextSpan(
                            text: 'Join HatodHub',
                            style: inter(
                                size: 13,
                                weight: FontWeight.w700,
                                color: kYellow),
                            recognizer: TapGestureRecognizer()
                              ..onTap = () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const RegisterNewPage(),
                                  ),
                                );
                              },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
