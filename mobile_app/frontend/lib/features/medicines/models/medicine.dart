class Medicine {
  const Medicine({
    required this.id,
    required this.medicineName,
    required this.mrp,
    required this.rate,
    required this.quantity,
    this.batchNo,
    this.expiryDate,
  });

  final String id;
  final String medicineName;
  final double mrp;
  final double rate;
  final int quantity;
  final String? batchNo;
  final DateTime? expiryDate;

  Medicine copyWith({
    String? medicineName,
    double? mrp,
    double? rate,
    int? quantity,
    String? batchNo,
    DateTime? expiryDate,
  }) {
    return Medicine(
      id: id,
      medicineName: medicineName ?? this.medicineName,
      mrp: mrp ?? this.mrp,
      rate: rate ?? this.rate,
      quantity: quantity ?? this.quantity,
      batchNo: batchNo ?? this.batchNo,
      expiryDate: expiryDate ?? this.expiryDate,
    );
  }

  factory Medicine.fromJson(Map<String, dynamic> json) {
    return Medicine(
      id: json['id'].toString(),
      medicineName: json['medicine_name']?.toString() ?? '',
      mrp: (json['mrp'] as num?)?.toDouble() ?? 0,
      rate: (json['rate'] as num?)?.toDouble() ?? 0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      batchNo: json['batch_no']?.toString(),
      expiryDate: json['expiry_date'] == null
          ? null
          : DateTime.tryParse(json['expiry_date'].toString()),
    );
  }
}
