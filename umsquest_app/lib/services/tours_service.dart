import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/campus_tour.dart';

/// Reads the curated tours (`tours`, written in the admin portal). Read
/// only. Only tours the admin turned on reach players, in the portal's order.
class ToursService {
  ToursService._();
  static final ToursService instance = ToursService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  List<CampusTour>? _cache;

  /// The active tours, read once per session ([refresh] reads again).
  Future<List<CampusTour>> fetchTours({bool refresh = false}) async {
    final cached = _cache;
    if (cached != null && !refresh) return cached;
    final snapshot = await _db.collection('tours').where('active', isEqualTo: true).get();
    final tours = [
      for (final doc in snapshot.docs) CampusTour.fromFirestore(doc.id, doc.data()),
    ]..sort(CampusTour.compare);
    // An empty answer from the web SDK's cache while it thinks it's offline
    // (see web_map_data.dart) isn't kept, so the next visit asks again.
    if (tours.isNotEmpty || !snapshot.metadata.isFromCache) _cache = tours;
    return tours;
  }
}
