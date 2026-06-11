import 'package:cloud_firestore/cloud_firestore.dart';
import 'home_driver.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hatodhub/utils/app_theme.dart';
import 'package:hatodhub/utils/routes.dart';
import 'earnings_driver.dart';
import 'ride_history_driver.dart';
import 'personal_info_driver.dart';

/// Represents a single rating given by a passenger to a driver.
class DriverRating {
  final String id;
  final String driverId;
  final String passengerId;
  final String? passengerName;
  final double rating; // 1.0 to 5.0
  final String? comment;
  final String? tripId;
  final DateTime createdAt;

  const DriverRating({
    required this.id,
    required this.driverId,
    required this.passengerId,
    this.passengerName,
    required this.rating,
    this.comment,
    this.tripId,
    required this.createdAt,
  });

  /// Creates a [DriverRating] from a Firestore document snapshot.
  factory DriverRating.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return DriverRating(
      id: doc.id,
      driverId: data['driverId'] as String,
      passengerId: data['passengerId'] as String,
      passengerName: data['passengerName'] as String?,
      rating: (data['rating'] as num).toDouble(),
      comment: data['comment'] as String?,
      tripId: data['tripId'] as String?,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
    );
  }

  /// Creates a [DriverRating] from a plain map (e.g., local storage or REST API).
  factory DriverRating.fromMap(Map<String, dynamic> map) {
    return DriverRating(
      id: map['id'] as String,
      driverId: map['driverId'] as String,
      passengerId: map['passengerId'] as String,
      passengerName: map['passengerName'] as String?,
      rating: (map['rating'] as num).toDouble(),
      comment: map['comment'] as String?,
      tripId: map['tripId'] as String?,
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  /// Converts this [DriverRating] to a map suitable for Firestore.
  Map<String, dynamic> toFirestore() {
    return {
      'driverId': driverId,
      'passengerId': passengerId,
      if (passengerName != null) 'passengerName': passengerName,
      'rating': rating,
      if (comment != null) 'comment': comment,
      if (tripId != null) 'tripId': tripId,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'driverId': driverId,
      'passengerId': passengerId,
      if (passengerName != null) 'passengerName': passengerName,
      'rating': rating,
      if (comment != null) 'comment': comment,
      if (tripId != null) 'tripId': tripId,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  DriverRating copyWith({
    String? id,
    String? driverId,
    String? passengerId,
    String? passengerName,
    double? rating,
    String? comment,
    String? tripId,
    DateTime? createdAt,
  }) {
    return DriverRating(
      id: id ?? this.id,
      driverId: driverId ?? this.driverId,
      passengerId: passengerId ?? this.passengerId,
      passengerName: passengerName ?? this.passengerName,
      rating: rating ?? this.rating,
      comment: comment ?? this.comment,
      tripId: tripId ?? this.tripId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  String toString() {
    return 'DriverRating(id: $id, driverId: $driverId, rating: $rating, '
        'passengerId: $passengerId, createdAt: $createdAt)';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriverRating &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}

/// Summary of all ratings for a specific driver.
class DriverRatingSummary {
  final String driverId;
  final double averageRating;
  final int totalRatings;
  final Map<int, int> ratingBreakdown; // e.g. {5: 10, 4: 5, 3: 2, 2: 1, 1: 0}
  final DateTime? lastRatedAt;

  const DriverRatingSummary({
    required this.driverId,
    required this.averageRating,
    required this.totalRatings,
    required this.ratingBreakdown,
    this.lastRatedAt,
  });

  /// Computes a [DriverRatingSummary] from a list of [DriverRating] objects.
  factory DriverRatingSummary.fromRatings(
    String driverId,
    List<DriverRating> ratings,
  ) {
    if (ratings.isEmpty) {
      return DriverRatingSummary(
        driverId: driverId,
        averageRating: 0.0,
        totalRatings: 0,
        ratingBreakdown: {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
      );
    }

    final breakdown = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    double sum = 0;
    DateTime? lastRated;

    for (final r in ratings) {
      final star = r.rating.round().clamp(1, 5);
      breakdown[star] = (breakdown[star] ?? 0) + 1;
      sum += r.rating;
      if (lastRated == null || r.createdAt.isAfter(lastRated)) {
        lastRated = r.createdAt;
      }
    }

    return DriverRatingSummary(
      driverId: driverId,
      averageRating: sum / ratings.length,
      totalRatings: ratings.length,
      ratingBreakdown: breakdown,
      lastRatedAt: lastRated,
    );
  }

  factory DriverRatingSummary.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final rawBreakdown =
        (data['ratingBreakdown'] as Map<String, dynamic>?) ?? {};
    return DriverRatingSummary(
      driverId: doc.id,
      averageRating: (data['averageRating'] as num? ?? 0).toDouble(),
      totalRatings: data['totalRatings'] as int? ?? 0,
      ratingBreakdown: rawBreakdown
          .map((key, value) => MapEntry(int.parse(key), value as int)),
      lastRatedAt: data['lastRatedAt'] != null
          ? (data['lastRatedAt'] as Timestamp).toDate()
          : null,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'averageRating': averageRating,
      'totalRatings': totalRatings,
      'ratingBreakdown':
          ratingBreakdown.map((k, v) => MapEntry(k.toString(), v)),
      if (lastRatedAt != null) 'lastRatedAt': Timestamp.fromDate(lastRatedAt!),
    };
  }

  @override
  String toString() {
    return 'DriverRatingSummary(driverId: $driverId, '
        'averageRating: ${averageRating.toStringAsFixed(2)}, '
        'totalRatings: $totalRatings)';
  }
}

/// Repository for fetching and submitting driver ratings from Firestore.
class DriverRatingRepository {
  final FirebaseFirestore _firestore;

  /// Collection path: `driver_ratings/{ratingId}`
  static const String _ratingsCollection = 'driver_ratings';

  /// Collection path: `driver_rating_summaries/{driverId}`
  static const String _summariesCollection = 'driver_rating_summaries';

  DriverRatingRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  // ---------------------------------------------------------------------------
  // READ
  // ---------------------------------------------------------------------------

  /// Returns all ratings that a specific driver has received.
  Future<List<DriverRating>> getRatingsForDriver(String driverId) async {
    final snapshot = await _firestore
        .collection(_ratingsCollection)
        .where('driverId', isEqualTo: driverId)
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map(DriverRating.fromFirestore).toList();
  }

  /// Streams all ratings for a driver in real-time.
  Stream<List<DriverRating>> watchRatingsForDriver(String driverId) {
    return _firestore
        .collection(_ratingsCollection)
        .where('driverId', isEqualTo: driverId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(DriverRating.fromFirestore).toList());
  }

  /// Returns the most recent [limit] ratings for a driver.
  Future<List<DriverRating>> getRecentRatings(
    String driverId, {
    int limit = 10,
  }) async {
    final snapshot = await _firestore
        .collection(_ratingsCollection)
        .where('driverId', isEqualTo: driverId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();

    return snapshot.docs.map(DriverRating.fromFirestore).toList();
  }

  /// Returns ratings within a date range for a driver.
  Future<List<DriverRating>> getRatingsByDateRange(
    String driverId, {
    required DateTime from,
    required DateTime to,
  }) async {
    final snapshot = await _firestore
        .collection(_ratingsCollection)
        .where('driverId', isEqualTo: driverId)
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(from),
            isLessThanOrEqualTo: Timestamp.fromDate(to))
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map(DriverRating.fromFirestore).toList();
  }

  /// Fetches ratings with a specific star value for a driver.
  Future<List<DriverRating>> getRatingsByStars(
    String driverId,
    int stars,
  ) async {
    assert(stars >= 1 && stars <= 5, 'Stars must be between 1 and 5');

    final snapshot = await _firestore
        .collection(_ratingsCollection)
        .where('driverId', isEqualTo: driverId)
        .where('rating',
            isGreaterThanOrEqualTo: stars - 0.5, isLessThan: stars + 0.5)
        .orderBy('rating')
        .orderBy('createdAt', descending: true)
        .get();

    return snapshot.docs.map(DriverRating.fromFirestore).toList();
  }

  /// Reads the pre-computed rating summary for a driver.
  Future<DriverRatingSummary?> getRatingSummary(String driverId) async {
    final doc =
        await _firestore.collection(_summariesCollection).doc(driverId).get();
    if (!doc.exists) return null;
    return DriverRatingSummary.fromFirestore(doc);
  }

  /// Streams the rating summary document for a driver in real-time.
  Stream<DriverRatingSummary?> watchRatingSummary(String driverId) {
    return _firestore
        .collection(_summariesCollection)
        .doc(driverId)
        .snapshots()
        .map((doc) =>
            doc.exists ? DriverRatingSummary.fromFirestore(doc) : null);
  }

  // ---------------------------------------------------------------------------
  // WRITE
  // ---------------------------------------------------------------------------

  /// Submits a new rating from a passenger and updates the driver's summary.
  ///
  /// Uses a Firestore transaction to keep the summary document consistent.
  Future<DriverRating> submitRating({
    required String driverId,
    required String passengerId,
    required double rating,
    String? passengerName,
    String? comment,
    String? tripId,
  }) async {
    assert(
      rating >= 1.0 && rating <= 5.0,
      'Rating must be between 1.0 and 5.0',
    );

    final ratingRef = _firestore.collection(_ratingsCollection).doc();
    final summaryRef =
        _firestore.collection(_summariesCollection).doc(driverId);

    final newRating = DriverRating(
      id: ratingRef.id,
      driverId: driverId,
      passengerId: passengerId,
      passengerName: passengerName,
      rating: rating,
      comment: comment,
      tripId: tripId,
      createdAt: DateTime.now(),
    );

    await _firestore.runTransaction((transaction) async {
      final summarySnap = await transaction.get(summaryRef);

      // --- Update rating summary atomically ---
      if (!summarySnap.exists) {
        transaction.set(summaryRef, {
          'averageRating': rating,
          'totalRatings': 1,
          'ratingBreakdown': {
            '1': 0,
            '2': 0,
            '3': 0,
            '4': 0,
            '5': 0,
            rating.round().toString(): 1,
          },
          'lastRatedAt': Timestamp.fromDate(newRating.createdAt),
        });
      } else {
        final data = summarySnap.data()!;
        final oldTotal = data['totalRatings'] as int;
        final oldAvg = (data['averageRating'] as num).toDouble();
        final newTotal = oldTotal + 1;
        final newAvg = ((oldAvg * oldTotal) + rating) / newTotal;
        final starKey = rating.round().toString();
        final breakdown =
            Map<String, dynamic>.from(data['ratingBreakdown'] as Map);
        breakdown[starKey] = ((breakdown[starKey] as int?) ?? 0) + 1;

        transaction.update(summaryRef, {
          'averageRating': newAvg,
          'totalRatings': newTotal,
          'ratingBreakdown': breakdown,
          'lastRatedAt': Timestamp.fromDate(newRating.createdAt),
        });
      }

      // --- Write the new rating document ---
      transaction.set(ratingRef, newRating.toFirestore());
    });

    return newRating;
  }

  /// Deletes a rating and adjusts the driver's summary accordingly.
  Future<void> deleteRating(DriverRating rating) async {
    final ratingRef = _firestore.collection(_ratingsCollection).doc(rating.id);
    final summaryRef =
        _firestore.collection(_summariesCollection).doc(rating.driverId);

    await _firestore.runTransaction((transaction) async {
      final summarySnap = await transaction.get(summaryRef);
      if (!summarySnap.exists) return;

      final data = summarySnap.data()!;
      final oldTotal = data['totalRatings'] as int;
      final oldAvg = (data['averageRating'] as num).toDouble();

      if (oldTotal <= 1) {
        transaction.delete(summaryRef);
      } else {
        final newTotal = oldTotal - 1;
        final newAvg = ((oldAvg * oldTotal) - rating.rating) / newTotal;
        final starKey = rating.rating.round().toString();
        final breakdown =
            Map<String, dynamic>.from(data['ratingBreakdown'] as Map);
        final current = (breakdown[starKey] as int?) ?? 0;
        if (current > 0) breakdown[starKey] = current - 1;

        transaction.update(summaryRef, {
          'averageRating': newAvg,
          'totalRatings': newTotal,
          'ratingBreakdown': breakdown,
        });
      }

      transaction.delete(ratingRef);
    });
  }

  // ---------------------------------------------------------------------------
  // UTILITY
  // ---------------------------------------------------------------------------

  /// Recomputes the summary document by scanning all ratings.
  /// Use this to repair an out-of-sync summary.
  Future<void> rebuildSummary(String driverId) async {
    final ratings = await getRatingsForDriver(driverId);
    final summary = DriverRatingSummary.fromRatings(driverId, ratings);
    await _firestore
        .collection(_summariesCollection)
        .doc(driverId)
        .set(summary.toFirestore());
  }
}

class DriversRatingPage extends StatefulWidget {
  final String userName;
  const DriversRatingPage({super.key, required this.userName});

  @override
  State<DriversRatingPage> createState() => _DriversRatingPageState();
}

class _DriversRatingPageState extends State<DriversRatingPage> {
  final _repo = DriverRatingRepository();
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F4),
      bottomNavigationBar: HatodHubNavBar(
        selectedIndex: 2,
        onTap: (i) {
          if (i == 2) return;
          switch (i) {
            case 0:
              Navigator.pushReplacement(
                  context, navRoute(HomeDriverPage(userName: widget.userName)));
              break;
            case 1:
              Navigator.pushReplacement(context,
                  navRoute(EarningsDriverPage(userName: widget.userName)));
              break;
            case 3:
              Navigator.pushReplacement(context,
                  navRoute(RideHistoryDriverPage(userName: widget.userName)));
              break;
            case 4:
              Navigator.pushReplacement(context,
                  navRoute(PersonalInfoDriverPage(userName: widget.userName)));
              break;
          }
        },
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Text('My Ratings',
                      style: kPoppins(size: 18, weight: FontWeight.bold)),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('ratings')
                    .doc(_uid)
                    .collection('reviews')
                    .orderBy('submittedAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return Center(
                      child: Text('No ratings yet',
                          style: kInter(size: 14, color: kGrey)),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final data = docs[i].data() as Map<String, dynamic>;
                      final storedName = data['passengerName'] as String? ?? '';
                      final comment = data['comment'] ?? '';
                      final chips =
                          (data['feedbackChips'] as List<dynamic>? ?? []);
                      final ts = data['submittedAt'] as Timestamp?;
                      final date = ts != null
                          ? '${ts.toDate().day}/${ts.toDate().month}/${ts.toDate().year}'
                          : '';

                      return FutureBuilder<QuerySnapshot>(
                        future: FirebaseFirestore.instance
                            .collection('users')
                            .where('accountType', isEqualTo: 'Passenger')
                            .where('fullName',
                                isGreaterThanOrEqualTo: storedName)
                            .where('fullName',
                                isLessThanOrEqualTo: '$storedName\uf8ff')
                            .limit(1)
                            .get(),
                        builder: (context, userSnap) {
                          // While loading, show storedName as fallback
                          String displayName =
                              storedName.isNotEmpty ? storedName : 'Passenger';

                          if (userSnap.hasData &&
                              userSnap.data!.docs.isNotEmpty) {
                            final userData = userSnap.data!.docs.first.data()
                                as Map<String, dynamic>;
                            displayName = userData['fullName'] ?? displayName;
                          }

                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: kCardDecoration(),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(displayName,
                                        style: kPoppins(
                                            size: 14, weight: FontWeight.w600)),
                                    const Spacer(),
                                    Text(date,
                                        style: kInter(size: 11, color: kGrey)),
                                  ],
                                ),
                                if (chips.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: chips.map((c) {
                                      final isPositive =
                                          c['type'] == 'positive';
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isPositive
                                              ? const Color(0xFFE8F5E9)
                                              : const Color(0xFFFFEBEE),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: isPositive
                                                ? const Color(0xFF4CAF50)
                                                : const Color(0xFFE53935),
                                          ),
                                        ),
                                        child: Text(
                                          c['label'] ?? '',
                                          style: kInter(
                                            size: 11,
                                            weight: FontWeight.w600,
                                            color: isPositive
                                                ? const Color(0xFF4CAF50)
                                                : const Color(0xFFE53935),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                                if (comment.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(comment,
                                      style: kInter(size: 12, color: kGrey)),
                                ],
                              ],
                            ),
                          );
                        },
                      );
                    },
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
