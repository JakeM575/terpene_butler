import '../../../models/dispensary.dart';
import 'base_provider.dart';

class JaneProvider implements DispensaryProvider {
  final String baseUrl;
  final String token;
  JaneProvider({required this.baseUrl, required this.token});

  @override
  Future<List<Dispensary>> searchNearby({
    required String query,
    required String location,
    int limit = 20,
  }) async {
    // TODO: implement Jane API logic or leave stub
    return [];
  }

  @override
  Future<List<MenuItem>> fetchMenu({required String dispensaryId}) async {
    return [];
  }
}
