class InvoiceDraftItem {
  const InvoiceDraftItem({
    required this.medicineName,
    required this.quantity,
    required this.rate,
    required this.mrp,
    this.batchNo,
    this.expiryDate,
    this.confidence = 0,
  });

  final String medicineName;
  final int quantity;
  final double rate;
  final double mrp;
  final String? batchNo;
  final String? expiryDate;
  final double confidence;

  Map<String, dynamic> toPurchaseJson() {
    return {
      'medicine_id': null,
      'medicine_name': medicineName,
      'batch_no': batchNo,
      'expiry_date': expiryDate,
      'quantity': quantity,
      'rate': rate,
      'mrp': mrp,
    };
  }
}

class InvoiceParseResult {
  const InvoiceParseResult({
    required this.supplierName,
    required this.billNo,
    required this.purchaseDate,
    required this.items,
    required this.confidence,
    required this.source,
    this.notes,
  });

  final String? supplierName;
  final String? billNo;
  final String? purchaseDate;
  final List<InvoiceDraftItem> items;
  final double confidence;
  final String source;
  final String? notes;

  bool get isConfident => confidence >= 0.72 && items.isNotEmpty;
}
