import '../../../core/models/invoice_row.dart';
import '../../../core/services/api_service.dart';

class InvoiceScanRepository {
  InvoiceScanRepository({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<Map<String, dynamic>> scan({
    required String rawText,
    required List<InvoiceRow> rows,
  }) async {
    final response = await _apiService.post('/ai/scan-invoice', {
      'raw_text': rawText,
      'rows': rows.map((row) => row.toJson()).toList(),
    }) as Map<String, dynamic>;
    return response;
  }
}
