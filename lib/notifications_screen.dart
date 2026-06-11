// hatodhub/lib/screens/passenger/notifications_screen.dart
// ─────────────────────────────────────────────────────────────────────────────
// Passenger Notifications Screen
//
// Firestore collection: notifications/{notifId}
//   Fields:
//     userId    : String  — the passenger userName (or UID) this belongs to
//     title     : String
//     body      : String
//     type      : String  — "ride_accepted" | "ride_completed" | "ride_cancelled"
//     bookingId : String
//     isRead    : bool
//     createdAt : Timestamp
//
// When the passenger taps a notification it is marked as read.
// For "ride_completed" notifications a "Done" / "Not Done" confirmation chip
// is shown so the passenger can acknowledge the trip.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

// ── Brand tokens (keep in sync with home_pass.dart) ──────────────────────────
const _kYellow = Color(0xFFFEBA17);
const _kBlack = Color(0xFF272727);
const _kWhite = Color(0xFFFFFFFF);
const _kLightGray = Color(0xFFAAAAAA);
const _kBorder = Color(0xFFE3E3E3);
const _kLightGrey = Color(0xFFF5F5F5);
const _kGreen = Color(0xFF22C55E);
const _kRed = Color(0xFFE53935);
const _kBlue = Color(0xFF3B82F6);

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

// ═══════════════════════════════════════════════════════════════════════════════
class NotificationsScreen extends StatelessWidget {
  final String userName;
  const NotificationsScreen({super.key, required this.userName});

  // ── Firestore ref ────────────────────────────────────────────────────────────
  CollectionReference get _notifCol =>
      FirebaseFirestore.instance.collection('notifications');

  // ── Mark notification as read ────────────────────────────────────────────────
  Future<void> _markRead(String docId) async {
    await _notifCol.doc(docId).update({'isRead': true});
  }

  // ── Mark all as read ─────────────────────────────────────────────────────────
  Future<void> _markAllRead(List<QueryDocumentSnapshot> docs) async {
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in docs) {
      if (!(doc['isRead'] as bool? ?? false)) {
        batch.update(doc.reference, {'isRead': true});
      }
    }
    await batch.commit();
  }

  @override
  Widget build(BuildContext context) {
    final query = _notifCol
        .where('userId', isEqualTo: userName)
        .orderBy('createdAt', descending: true);

    return Scaffold(
      backgroundColor: _kLightGrey,
      appBar: AppBar(
        backgroundColor: _kWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: _kBlack, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Notifications',
            style: _poppins(size: 17, weight: FontWeight.w700, color: _kBlack)),
        centerTitle: true,
        actions: [
          StreamBuilder<QuerySnapshot>(
            stream: query.snapshots(),
            builder: (context, snap) {
              final docs = snap.data?.docs ?? [];
              final hasUnread =
                  docs.any((d) => !(d['isRead'] as bool? ?? false));
              if (!hasUnread) return const SizedBox();
              return TextButton(
                onPressed: () => _markAllRead(docs.cast()),
                child: Text('Mark all read',
                    style: _inter(
                        size: 12, weight: FontWeight.w600, color: _kYellow)),
              );
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _kBorder),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: query.snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: _kYellow));
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return _EmptyState();
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            physics: const BouncingScrollPhysics(),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final doc = docs[i];
              final data = doc.data() as Map<String, dynamic>;
              return _NotifCard(
                docId: doc.id,
                data: data,
                onTap: () => _markRead(doc.id),
              );
            },
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// NOTIFICATION CARD
// ─────────────────────────────────────────────────────────────────────────────
class _NotifCard extends StatelessWidget {
  final String docId;
  final Map<String, dynamic> data;
  final VoidCallback onTap;

  const _NotifCard({
    required this.docId,
    required this.data,
    required this.onTap,
  });

  // ── Derive display values from type ─────────────────────────────────────────
  _NotifStyle get _style {
    switch (data['type'] as String? ?? '') {
      case 'ride_accepted':
        return _NotifStyle(
          icon: Icons.electric_rickshaw_rounded,
          iconBg: _kBlue.withOpacity(0.12),
          iconColor: _kBlue,
          accentColor: _kBlue,
        );
      case 'ride_completed':
        return _NotifStyle(
          icon: Icons.check_circle_rounded,
          iconBg: _kGreen.withOpacity(0.12),
          iconColor: _kGreen,
          accentColor: _kGreen,
        );
      case 'ride_cancelled':
        return _NotifStyle(
          icon: Icons.cancel_rounded,
          iconBg: _kRed.withOpacity(0.12),
          iconColor: _kRed,
          accentColor: _kRed,
        );
      default:
        return _NotifStyle(
          icon: Icons.notifications_rounded,
          iconBg: _kYellow.withOpacity(0.12),
          iconColor: _kYellow,
          accentColor: _kYellow,
        );
    }
  }

  String _timeAgo(dynamic ts) {
    if (ts == null) return '';
    final dt = (ts as Timestamp).toDate();
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('MMM d, h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final isRead = data['isRead'] as bool? ?? false;
    final type = data['type'] as String? ?? '';
    final isCompleted = type == 'ride_completed';
    final tripAcknowledged = data['tripAcknowledged'] as String?;
    final style = _style;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isRead ? _kWhite : _kYellow.withOpacity(0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isRead ? _kBorder : _kYellow.withOpacity(0.35),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon circle
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: style.iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(style.icon, color: style.iconColor, size: 22),
                ),
                const SizedBox(width: 12),

                // Text
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              data['title'] as String? ?? 'Notification',
                              style: _poppins(
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: _kBlack),
                            ),
                          ),
                          if (!isRead)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(left: 6, top: 4),
                              decoration: const BoxDecoration(
                                color: _kYellow,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        data['body'] as String? ?? '',
                        style:
                            _inter(size: 12, color: _kBlack.withOpacity(0.6)),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _timeAgo(data['createdAt']),
                        style: _inter(size: 11, color: _kLightGray),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // ── Trip acknowledgement chips (only for completed rides) ──────────
            if (isCompleted) ...[
              const SizedBox(height: 12),
              const Divider(height: 1, color: _kBorder),
              const SizedBox(height: 10),
              Text('Is your trip done?',
                  style: _inter(
                      size: 12,
                      weight: FontWeight.w600,
                      color: _kBlack.withOpacity(0.7))),
              const SizedBox(height: 8),
              if (tripAcknowledged == null)
                _AcknowledgeButtons(docId: docId)
              else
                _AcknowledgedBadge(ack: tripAcknowledged),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// DONE / NOT DONE BUTTONS
// ─────────────────────────────────────────────────────────────────────────────
class _AcknowledgeButtons extends StatefulWidget {
  final String docId;
  const _AcknowledgeButtons({required this.docId});

  @override
  State<_AcknowledgeButtons> createState() => _AcknowledgeButtonsState();
}

class _AcknowledgeButtonsState extends State<_AcknowledgeButtons> {
  bool _loading = false;

  Future<void> _ack(String value) async {
    setState(() => _loading = true);
    await FirebaseFirestore.instance
        .collection('notifications')
        .doc(widget.docId)
        .update({
      'tripAcknowledged': value,
      'isRead': true,
    });
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
          child: SizedBox(
              width: 20,
              height: 20,
              child:
                  CircularProgressIndicator(strokeWidth: 2, color: _kYellow)));
    }
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _ack('done'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: _kGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text('✓  Done',
                    style: _inter(
                        size: 13, weight: FontWeight.w700, color: _kWhite)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: () => _ack('not_done'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: _kRed.withOpacity(0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kRed.withOpacity(0.4)),
              ),
              child: Center(
                child: Text('✕  Not Done',
                    style: _inter(
                        size: 13, weight: FontWeight.w700, color: _kRed)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ALREADY ACKNOWLEDGED BADGE
// ─────────────────────────────────────────────────────────────────────────────
class _AcknowledgedBadge extends StatelessWidget {
  final String ack;
  const _AcknowledgedBadge({required this.ack});

  @override
  Widget build(BuildContext context) {
    final isDone = ack == 'done';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDone ? _kGreen.withOpacity(0.10) : _kRed.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDone ? _kGreen.withOpacity(0.35) : _kRed.withOpacity(0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isDone ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: isDone ? _kGreen : _kRed,
            size: 16,
          ),
          const SizedBox(width: 6),
          Text(
            isDone ? 'Trip confirmed as Done' : 'Reported as Not Done',
            style: _inter(
                size: 12,
                weight: FontWeight.w600,
                color: isDone ? _kGreen : _kRed),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EMPTY STATE
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: _kYellow.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.notifications_off_rounded,
                color: _kYellow, size: 38),
          ),
          const SizedBox(height: 18),
          Text('No notifications yet',
              style:
                  _poppins(size: 16, weight: FontWeight.w700, color: _kBlack)),
          const SizedBox(height: 6),
          Text('You will be notified when a driver accepts\nyour booking.',
              textAlign: TextAlign.center,
              style: _inter(size: 13, color: _kLightGray)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HELPER MODEL
// ─────────────────────────────────────────────────────────────────────────────
class _NotifStyle {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color accentColor;
  const _NotifStyle({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.accentColor,
  });
}
