import '../../../core/services/api_service.dart';

class MedicineScanRepository {
  MedicineScanRepository({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<Map<String, dynamic>> scan(String rawText) async {
    final response = await _apiService.post('/ai/scan-medicine', {
      'raw_text': rawText,
    }) as Map<String, dynamic>;
    return response;
  }
}
