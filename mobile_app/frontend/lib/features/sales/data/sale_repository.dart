import '../../../core/services/api_service.dart';
import '../../medicines/models/medicine.dart';

class SaleRepository {
  SaleRepository({ApiService? apiService}) : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<void> create({
    required String billNo,
    required String customerName,
    required Medicine medicine,
    required int quantity,
    required double rate,
  }) async {
    await _apiService.post('/sales', {
      'bill_no': billNo,
      'customer_name': customerName,
      'items': [
        {
          'medicine_id': medicine.id,
          'quantity': quantity,
          'rate': rate,
        }
      ],
    });
  }
}
