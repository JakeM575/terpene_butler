import '../../../models/dispensary.dart';
import 'base_provider.dart';

class YelpProvider implements DispensaryProvider {
  final String apiKey;
  YelpProvider(this.apiKey);

  @override
  Future<List<Dispensary>> searchNearby({
    required String query,
    required String location,
    int limit = 20,
  }) async {
    // TODO: implement Yelp logic or leave empty for now
    return [];
  }

  @override
  Future<List<MenuItem>> fetchMenu({required String dispensaryId}) async {
    return [];
  }
}
