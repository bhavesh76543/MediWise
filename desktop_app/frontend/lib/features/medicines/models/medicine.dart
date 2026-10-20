class Medicine {
  const Medicine(this.data);
  final Map<String, dynamic> data;

  String get id => data['id'] as String;
  String get name => data['medicine_name'] as String;
  String get batch => (data['batch_no'] as String?) ?? '';
  String get expiry => (data['expiry_date'] as String?) ?? '';
  String get mrp => data['mrp'].toString();
  String get rate => data['rate'].toString();
  int get quantity => data['quantity'] as int;
  String get key => name.trim().toLowerCase();
  String get baseUnit => data['base_unit'] as String? ?? 'unit';
  int get unitsPerStrip => data['units_per_strip'] as int? ?? 1;
  int get stripsPerBox => data['strips_per_box'] as int? ?? 1;
  int? get lowStockThreshold => data['low_stock_threshold'] as int?;
  int? get reorderTarget => data['reorder_target'] as int?;
  int get nearExpiryDays => data['near_expiry_days'] as int? ?? 90;

  Map<String, int> get quantityUnits => {
    baseUnit: 1,
    if (unitsPerStrip > 1) 'strip': unitsPerStrip,
    if (unitsPerStrip * stripsPerBox > 1) 'box': unitsPerStrip * stripsPerBox,
  };

  String get stockLabel => '$quantity $baseUnit';

  String get packLabel => [
    if (unitsPerStrip > 1) '1 strip = $unitsPerStrip $baseUnit',
    if (unitsPerStrip * stripsPerBox > 1) '1 box = ${unitsPerStrip * stripsPerBox} $baseUnit',
  ].join(' | ');
}
