typedef Json = Map<String, dynamic>;

enum BillKind { purchase, sale, exchange }

class Medicine {
  const Medicine({required this.id, required this.name, required this.quantity,
    required this.rate, required this.mrp, this.batch, this.expiry});

  final String id;
  final String name;
  final String? batch;
  final String? expiry;
  final int quantity;
  final double rate;
  final double mrp;

  factory Medicine.fromJson(Json json) => Medicine(
    id: json['id'].toString(), name: json['medicine_name'].toString(),
    batch: json['batch_no']?.toString(), expiry: json['expiry_date']?.toString(),
    quantity: (json['quantity'] as num).toInt(),
    rate: double.parse(json['rate'].toString()), mrp: double.parse(json['mrp'].toString()));
}

class BillLine {
  const BillLine({required this.medicineId, required this.name, required this.batch,
    required this.expiry, required this.quantity, required this.ratePaise,
    required this.mrpPaise, this.available});

  final String? medicineId;
  final String name;
  final String? batch;
  final String? expiry;
  final int quantity;
  final int ratePaise;
  final int mrpPaise;
  final int? available;

  int get totalPaise => quantity * ratePaise;

  Json toJson({bool exchange = false}) => {
    'medicine_id': medicineId, 'medicine_name': name, 'batch_no': batch,
    'expiry_date': expiry, 'quantity': quantity,
    'rate': (ratePaise / 100).toStringAsFixed(2),
    'mrp': (mrpPaise / 100).toStringAsFixed(2),
  };
}

int paise(String value) => ((double.tryParse(value.trim()) ?? 0) * 100).round();
String money(num value) => 'Rs ${value.toStringAsFixed(2)}';
String isoDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String dateText(Object? date) => date == null || date.toString().isEmpty ? '-' : date.toString().split('T').first;
