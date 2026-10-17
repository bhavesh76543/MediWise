import '../../../core/config/app_config.dart';
import '../../../core/services/supabase_service.dart';

class StockRepository {
  Future<List<Map<String, dynamic>>> transactionsPage({
    required int offset,
    required int limit,
  }) async {
    if (AppConfig.demoUserId.isEmpty) {
      throw Exception('DEMO_USER_ID is missing in Flutter config');
    }

    final response = await SupabaseService.client
        .from('stock_transactions')
        .select('*')
        .eq('user_id', AppConfig.demoUserId)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return response.cast<Map<String, dynamic>>();
  }
}
