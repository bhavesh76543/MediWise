import 'medicine.dart';

class MedicineGroup {
  MedicineGroup({
    required this.name,
    required List<Medicine> batches,
  }) : batches = _sortBatches(batches);

  final String name;
  final List<Medicine> batches;

  int get totalQuantity {
    return batches.fold(0, (total, medicine) => total + medicine.quantity);
  }

  DateTime? get nearestExpiry {
    final datedBatches = batches.where((medicine) => medicine.expiryDate != null);
    if (datedBatches.isEmpty) {
      return null;
    }
    return datedBatches.first.expiryDate;
  }

  int get batchCount => batches.length;

  static List<MedicineGroup> fromMedicines(List<Medicine> medicines) {
    final groups = <String, List<Medicine>>{};
    for (final medicine in medicines) {
      final key = medicine.medicineName.trim().toLowerCase();
      groups.putIfAbsent(key, () => []).add(medicine);
    }

    final result = groups.values
        .map(
          (batches) => MedicineGroup(
            name: batches.first.medicineName,
            batches: batches,
          ),
        )
        .toList();

    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  static List<Medicine> _sortBatches(List<Medicine> medicines) {
    final sorted = List<Medicine>.of(medicines);
    sorted.sort((a, b) {
      final aExpiry = a.expiryDate;
      final bExpiry = b.expiryDate;
      if (aExpiry == null && bExpiry == null) {
        return a.batchNo.toString().compareTo(b.batchNo.toString());
      }
      if (aExpiry == null) return 1;
      if (bExpiry == null) return -1;
      return aExpiry.compareTo(bExpiry);
    });
    return sorted;
  }
}
