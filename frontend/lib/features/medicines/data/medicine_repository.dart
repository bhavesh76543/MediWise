import '../../../core/services/api_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/services/supabase_service.dart';
import '../models/medicine.dart';

class MedicineRepository {
  MedicineRepository({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<List<Medicine>> listPage({
    required int offset,
    required int limit,
  }) async {
    if (AppConfig.demoUserId.isEmpty) {
      throw Exception('DEMO_USER_ID is missing in Flutter config');
    }

    final response = await SupabaseService.client
        .from('medicines')
        .select(
          'id,user_id,medicine_name,mrp,rate,batch_no,expiry_date,quantity,created_at,updated_at',
        )
        .eq('user_id', AppConfig.demoUserId)
        .order('medicine_name')
        .range(offset, offset + limit - 1);

    return response
        .map((item) => Medicine.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> create({
    required String medicineName,
    required double mrp,
    required double rate,
    required int quantity,
    String? batchNo,
    String? expiryDate,
  }) async {
    await _apiService.post('/medicines', {
      'medicine_name': medicineName,
      'mrp': mrp,
      'rate': rate,
      'batch_no': batchNo,
      'expiry_date': expiryDate,
      'quantity': quantity,
    });
  }

  Future<void> update(
    String medicineId, {
    required String medicineName,
    required double mrp,
    required double rate,
    required int quantity,
    String? batchNo,
    String? expiryDate,
  }) async {
    await _apiService.patch('/medicines/$medicineId', {
      'medicine_name': medicineName,
      'mrp': mrp,
      'rate': rate,
      'batch_no': batchNo,
      'expiry_date': expiryDate,
      'quantity': quantity,
    });
  }

  Future<void> delete(String medicineId) async {
    await _apiService.delete('/medicines/$medicineId');
  }
}
