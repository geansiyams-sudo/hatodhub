// hatodhub/lib/screens/driver/voucher_driver.dart
// ─────────────────────────────────────────────────────────────────────────────
// Driver Vouchers and Rewards screen.
// Typically reached from the Earnings tab's "View Rewards" CTA.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'home_driver.dart';
import 'ride_history_driver.dart';
import 'personal_info_driver.dart';

// ─── Extra tokens unique to this screen ───────────────────────────────────
const _kCardWarm = Color(0xFFFAF3E8);
const _kGoldDark = Color(0xFFB8860B);

const _kVoucherCardBg = Color(0xFFFFEBEE);
const _kVoucherAccent = Color(0xFFE53935);

// ─── Models ────────────────────────────────────────────────────────────────
class _Reward {
  final String pts;
  final String title;
  final String description;

  const _Reward({
    required this.pts,
    required this.title,
    required this.description,
  });
}

// FIX: Removed unused `badge` field that was declared but never passed in
// any constructor call, causing a compile error.
class _Voucher {
  final String title;
  final String description;

  const _Voucher({
    required this.title,
    required this.description,
  });
}

// ─── Page ──────────────────────────────────────────────────────────────────

class VoucherDriverPage extends StatefulWidget {
  const VoucherDriverPage({super.key});

  @override
  State<VoucherDriverPage> createState() => _VoucherDriverPageState();
}

class _VoucherDriverPageState extends State<VoucherDriverPage>
    with SingleTickerProviderStateMixin {
  int _activeNav = 1; // Earnings tab

  late final AnimationController _fadeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );
  late final Animation<double> _fadeAnim =
      CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
  late final Animation<Offset> _slideAnim =
      Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
          .animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut));

  static const _rewards = [
    _Reward(
      pts: '3,000 pts',
      title: 'Free Fuel Voucher',
      description:
          'Redeem for a ₱100 fuel discount voucher at partner stations.',
    ),
    _Reward(
      pts: '1,000 pts',
      title: 'Ride Bonus Cash',
      description: 'Get ₱50 bonus cash added directly to your wallet.',
    ),
    _Reward(
      pts: '8,000 pts',
      title: 'Premium Shield',
      description: 'One-month accident insurance coverage for your pedicab.',
    ),
    _Reward(
      pts: '10,000 pts',
      title: 'Platinum Upgrade',
      description:
          'Unlock Platinum tier early and enjoy priority ride matching.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _handleNavTap(int i) {
    if (i == _activeNav) return;
    switch (i) {
      case 0:
        Navigator.pushReplacement(
            context, navRoute(const HomeDriverPage(userName: '')));
        break;
      case 1:
        Navigator.maybePop(context); // back to Earnings
        break;
      case 2:
        setState(() => _activeNav = i); // Ratings placeholder
        break;
      case 3:
        Navigator.pushReplacement(
            context, navRoute(const RideHistoryDriverPage(userName: '')));
        break;
      case 4:
        Navigator.pushReplacement(
            context, navRoute(const PersonalInfoDriverPage(userName: '')));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLightGrey,
      body: SafeArea(
        bottom: false,
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SlideTransition(
            position: _slideAnim,
            child: Column(
              children: [
                _TopBar(onBack: () => Navigator.maybePop(context)),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(kHPad, 18, kHPad, 8),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _PointsCard(),
                        const SizedBox(height: 22),
                        _ActiveVouchersSection(),
                        const SizedBox(height: 22),
                        Text('Available Rewards',
                            style: kPoppins(size: 16, weight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        ...List.generate(
                          _rewards.length,
                          (i) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _RewardCard(reward: _rewards[i], index: i),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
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
          Text('Vouchers and Rewards',
              style: kPoppins(size: 18, weight: FontWeight.w700)),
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

// ─── Points Card ───────────────────────────────────────────────────────────

class _PointsCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: _kCardWarm,
        borderRadius: BorderRadius.circular(kRadiusL),
        border: Border.all(color: kYellow.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total Points',
                        style: kInter(
                            size: 12,
                            weight: FontWeight.w500,
                            color: kBlack.withOpacity(0.55))),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('3,067',
                            style: kPoppins(size: 30, weight: FontWeight.w800)),
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('pts',
                              style: kInter(
                                  size: 13,
                                  weight: FontWeight.w500,
                                  color: kBlack.withOpacity(0.55))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('930 pts until Platinum',
                        style:
                            kInter(size: 11, color: kBlack.withOpacity(0.45))),
                  ],
                ),
              ),
              Column(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: kYellow.withOpacity(0.2),
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: kYellow.withOpacity(0.5), width: 2),
                    ),
                    child: Icon(Icons.military_tech_rounded,
                        size: 30, color: _kGoldDark),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Gold Tier Artisan',
                          style: kInter(
                              size: 10,
                              weight: FontWeight.w600,
                              color: _kGoldDark)),
                      const SizedBox(width: 3),
                      Icon(Icons.info_outline_rounded,
                          size: 11, color: _kGoldDark.withOpacity(0.6)),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: 0.68,
              minHeight: 6,
              backgroundColor: kYellow.withOpacity(0.18),
              valueColor: const AlwaysStoppedAnimation(kYellow),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Active Vouchers Section ───────────────────────────────────────────────

class _ActiveVouchersSection extends StatelessWidget {
  static const _vouchers = [
    _Voucher(
      title: 'Free Ride Promo',
      description: 'Valid for one free ride up to 3 km. Expires May 31.',
    ),
    _Voucher(
      title: '₱20 Fuel Discount',
      description: 'Show this voucher at partner fuel stations.',
    ),
    _Voucher(
      title: 'Bonus Trip Points',
      description: 'Earn 2× points on every trip this weekend.',
    ),
    _Voucher(
      title: 'Referral Reward',
      description: 'Invited a new driver — claim your ₱50 bonus.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Active Vouchers',
                style: kPoppins(size: 16, weight: FontWeight.w700)),
            TapScale(
              onTap: () {},
              child: Text('View All',
                  style: kInter(
                      size: 12, weight: FontWeight.w600, color: kYellow)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _VoucherCardRow(vouchers: _vouchers),
      ],
    );
  }
}

// ─── Voucher Card Row ──────────────────────────────────────────────────────

class _VoucherCardRow extends StatelessWidget {
  final List<_Voucher> vouchers;
  const _VoucherCardRow({required this.vouchers});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 138,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: vouchers.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          return _VoucherCard(voucher: vouchers[index]);
        },
      ),
    );
  }
}

// ─── Voucher Card ──────────────────────────────────────────────────────────

class _VoucherCard extends StatelessWidget {
  final _Voucher voucher;
  const _VoucherCard({required this.voucher});

  @override
  Widget build(BuildContext context) {
    return TapScale(
      onTap: () {
        // TODO: open voucher detail
      },
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kVoucherCardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _kVoucherAccent.withOpacity(0.22),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: _kVoucherAccent.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // FIX: Replaced `voucher.badge` (removed field) with a
                // hardcoded 'Voucher' label, which was the original intent.
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _kVoucherAccent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Voucher',
                    style: kInter(
                      size: 10,
                      weight: FontWeight.w700,
                      color: kWhite,
                    ),
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _kVoucherAccent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.confirmation_number_rounded,
                    color: _kVoucherAccent,
                    size: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              voucher.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: kPoppins(size: 13, weight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              voucher.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: kInter(
                size: 11,
                weight: FontWeight.w400,
                color: kBlack.withOpacity(0.55),
              ).copyWith(height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Reward Card ───────────────────────────────────────────────────────────

class _RewardCard extends StatefulWidget {
  final _Reward reward;
  final int index;
  const _RewardCard({required this.reward, required this.index});

  @override
  State<_RewardCard> createState() => _RewardCardState();
}

class _RewardCardState extends State<_RewardCard>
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

  bool _claimed = false;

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

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: kCardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _kCardWarm,
                  borderRadius: BorderRadius.circular(20),
                  border:
                      Border.all(color: kYellow.withOpacity(0.35), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.local_offer_rounded,
                        size: 11, color: _kGoldDark),
                    const SizedBox(width: 4),
                    Text(widget.reward.pts,
                        style: kInter(
                            size: 10.5,
                            weight: FontWeight.w600,
                            color: _kGoldDark)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(widget.reward.title,
                  style: kPoppins(size: 13.5, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(widget.reward.description,
                  style: kInter(size: 11.5, color: kBlack.withOpacity(0.55))),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TapScale(
                  onTap: () => setState(() => _claimed = !_claimed),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                    decoration: BoxDecoration(
                      color: _claimed ? kGrey.withOpacity(0.15) : kYellow,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: _claimed
                          ? []
                          : [
                              BoxShadow(
                                color: kYellow.withOpacity(0.4),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                    ),
                    child: Text(
                      _claimed ? 'Claimed ✓' : 'Claim Reward',
                      style: kInter(
                        size: 12,
                        weight: FontWeight.w700,
                        color: _claimed ? kGrey : kBlack,
                      ),
                    ),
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
