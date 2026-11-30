import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/feedback_submission.dart';

/// Sends feedback to Firestore's `feedback` collection and reads back the
/// player's own feedback (status and replies) for My Feedback. Reviewing
/// and replying happen in the admin portal's Insights & Reports.
class FeedbackService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _collection => _db.collection('feedback');

  Future<String> submitFeedback(FeedbackSubmission feedback) async {
    final ref = await _collection.add(feedback.toFirestoreMap());
    return ref.id;
  }

  /// This player's feedback, newest first.
  Future<List<FeedbackItem>> fetchMyFeedback(String userId) async {
    final snapshot = await _collection.where('userId', isEqualTo: userId).get();
    final items = snapshot.docs.map((doc) => FeedbackItem.fromFirestore(doc.id, doc.data())).toList();
    items.sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
    return items;
  }
}
