import '../../../models/dispensary.dart';

abstract class DispensaryProvider {
  Future<List<Dispensary>> searchNearby({
    required String query,
    required String location,
    int limit,
  });

  Future<List<MenuItem>> fetchMenu({required String dispensaryId});
}
