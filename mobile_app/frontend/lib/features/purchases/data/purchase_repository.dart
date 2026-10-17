import '../../../core/services/api_service.dart';
import '../models/invoice_parse_result.dart';

class PurchaseRepository {
  PurchaseRepository({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<void> create({
    required String billNo,
    required String supplierName,
    required String medicineName,
    required int quantity,
    required double rate,
    required double mrp,
    String? medicineId,
    String? batchNo,
    String? expiryDate,
  }) async {
    await _apiService.post('/purchases', {
      'bill_no': billNo,
      'supplier_name': supplierName,
      'items': [
        {
          'medicine_id': medicineId,
          'medicine_name': medicineName,
          'batch_no': batchNo,
          'expiry_date': expiryDate,
          'quantity': quantity,
          'rate': rate,
          'mrp': mrp,
        }
      ],
    });
  }

  Future<void> createFromInvoiceDraft(InvoiceParseResult draft) async {
    await _apiService.post('/purchases', {
      'bill_no': draft.billNo,
      'supplier_name': draft.supplierName,
      'purchase_date': draft.purchaseDate,
      'notes': 'Created from invoice scan (${draft.source}, confidence ${draft.confidence.toStringAsFixed(2)})',
      'items': draft.items.map((item) => item.toPurchaseJson()).toList(),
    });
  }
}
