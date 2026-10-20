import 'package:mediwise_pc/features/medicines/models/medicine.dart';

class StockAlert {
  StockAlert(this.batches, {DateTime? today})
      : today = DateTime.utc((today ?? DateTime.now()).year,
            (today ?? DateTime.now()).month, (today ?? DateTime.now()).day);

  final List<Medicine> batches;
  final DateTime today;
  Medicine get medicine => batches.first;
  int get total => batches.fold(0, (sum, batch) => sum + batch.quantity);

  int? daysToExpiry(Medicine batch) {
    final expiry = DateTime.tryParse(batch.expiry);
    if (expiry == null) return null;
    return DateTime.utc(expiry.year, expiry.month, expiry.day).difference(today).inDays;
  }

  bool isExpired(Medicine batch) => (daysToExpiry(batch) ?? 1) < 0;
  bool isNearExpiry(Medicine batch) {
    final days = daysToExpiry(batch);
    return batch.quantity > 0 && days != null && days >= 0 && days <= medicine.nearExpiryDays;
  }

  List<Medicine> get expired => batches.where((batch) => batch.quantity > 0 && isExpired(batch)).toList();
  List<Medicine> get nearExpiry => batches.where(isNearExpiry).toList();
  int get usable => batches.where((batch) => !isExpired(batch))
      .fold(0, (sum, batch) => sum + batch.quantity);
  bool get lowStock => medicine.lowStockThreshold != null && usable <= medicine.lowStockThreshold!;
  int get target => medicine.reorderTarget ??
      ((medicine.lowStockThreshold ?? 0) * 2).clamp(1, 2147483647).toInt();
  int get reorderQuantity => lowStock ? (target - usable).clamp(0, 2147483647).toInt() : 0;
}
