int moneyCents(dynamic value) {
  final text = value?.toString().trim() ?? '0';
  if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(text)) {
    throw const FormatException('Enter an amount with up to 2 decimals');
  }
  final parts = text.split('.');
  return int.parse(parts.first) * 100 + (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
}

String centsText(int value) => '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';

int discountCents(int gross, String kind, dynamic value) {
  final amount = moneyCents(value ?? '0');
  if ((kind == 'percent' && amount > 10000) || (kind != 'percent' && amount > gross)) {
    throw const FormatException('Discount exceeds the item or bill amount');
  }
  // Integer paise, rounded half-up just like the backend Decimal calculation.
  return kind == 'percent' ? (gross * amount + 5000) ~/ 10000 : amount;
}

int lineGross(Map<String, dynamic> item) {
  final quantity = item['quantity'] as int;
  final rate = moneyCents(item['rate']);
  if (quantity < 1 || quantity > 2147483647 || (rate > 0 && quantity > 999999999999 ~/ rate)) {
    throw const FormatException('Item amount exceeds the supported limit');
  }
  return quantity * rate;
}
int lineDiscount(Map<String, dynamic> item) => discountCents(lineGross(item),
    item['discount_type']?.toString() ?? 'amount', item['discount_value']);
int lineNet(Map<String, dynamic> item) => lineGross(item) - lineDiscount(item);

Map<String, int> calculateSale(List<Map<String, dynamic>> items, String kind, dynamic value) {
  final gross = items.fold<int>(0, (sum, item) => sum + lineGross(item));
  if (gross > 999999999999) throw const FormatException('Bill amount exceeds the supported limit');
  final reductions = items.fold<int>(0, (sum, item) => sum + lineDiscount(item));
  final discount = discountCents(gross - reductions, kind, value);
  return {'gross': gross, 'item_discount': reductions, 'bill_discount': discount,
    'total': gross - reductions - discount};
}
