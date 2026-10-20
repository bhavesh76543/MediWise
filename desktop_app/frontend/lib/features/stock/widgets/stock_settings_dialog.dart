import 'package:flutter/material.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';

class StockSettingsDialog extends StatefulWidget {
  const StockSettingsDialog({super.key, required this.medicines});
  final List<Medicine> medicines;

  @override
  State<StockSettingsDialog> createState() => _StockSettingsDialogState();
}

class _StockSettingsDialogState extends State<StockSettingsDialog> {
  final form = GlobalKey<FormState>();
  late final first = widget.medicines.first;
  late String baseUnit = first.baseUnit;
  late bool lowStockEnabled = first.lowStockThreshold != null;
  late final threshold = TextEditingController(text: first.lowStockThreshold?.toString() ?? '');
  late final target = TextEditingController(text: first.reorderTarget?.toString() ?? '');
  late final expiryDays = TextEditingController(text: '${first.nearExpiryDays}');
  late final unitsPerStrip = TextEditingController(text: '${first.unitsPerStrip}');
  late final stripsPerBox = TextEditingController(text: '${first.stripsPerBox}');
  bool get bulk => widget.medicines.length > 1;

  @override
  void dispose() {
    for (final controller in [threshold, target, expiryDays, unitsPerStrip, stripsPerBox]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? integer(String? text, int min, int max, {bool optional = false}) {
    if (optional && (text == null || text.trim().isEmpty)) return null;
    final value = int.tryParse(text?.trim() ?? '');
    return value == null || value < min || value > max ? 'Enter $min to $max' : null;
  }

  void save() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(context, {
      'medicine_ids': widget.medicines.map((medicine) => medicine.id).toList(),
      'low_stock_threshold': lowStockEnabled ? int.parse(threshold.text.trim()) : null,
      'reorder_target': lowStockEnabled && target.text.trim().isNotEmpty ? int.parse(target.text.trim()) : null,
      'near_expiry_days': int.parse(expiryDays.text.trim()),
      if (!bulk) ...{
        'base_unit': baseUnit,
        'units_per_strip': int.parse(unitsPerStrip.text.trim()),
        'strips_per_box': int.parse(stripsPerBox.text.trim()),
      },
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(bulk ? 'Stock alerts: ${widget.medicines.length} medicines' : '${first.name}: stock settings'),
    content: SizedBox(width: 480, child: SingleChildScrollView(child: Form(key: form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!bulk) ...[
          DropdownButtonFormField<String>(initialValue: baseUnit,
            decoration: const InputDecoration(labelText: 'Base stock / price unit'),
            items: ['unit', 'tablet', 'capsule', 'bottle', 'tube', 'sachet', 'ampoule', 'vial']
                .map((value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
            onChanged: (value) => setState(() => baseUnit = value!)),
          TextFormField(controller: unitsPerStrip, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: '$baseUnit per strip'),
            validator: (text) => integer(text, 1, 1000000)),
          TextFormField(controller: stripsPerBox, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Strips per box'),
            validator: (text) {
              final issue = integer(text, 1, 1000000);
              if (issue != null) return issue;
              return (int.tryParse(unitsPerStrip.text) ?? 1) * int.parse(text!.trim()) > 2147483647
                  ? 'Box size exceeds stock limit' : null;
            }),
          const SizedBox(height: 16),
        ],
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Low-stock alerts'),
          value: lowStockEnabled, onChanged: (value) => setState(() => lowStockEnabled = value)),
        if (lowStockEnabled) ...[
          TextFormField(controller: threshold, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: bulk ? 'Threshold (base units)' : 'Threshold ($baseUnit)'),
            validator: (text) => integer(text, 0, 2147483646)),
          TextFormField(controller: target, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Reorder target (base units)', hintText: 'Automatic: twice threshold, minimum 1'),
            validator: (text) {
              final issue = integer(text, 1, 2147483647, optional: true);
              if (issue != null || text == null || text.trim().isEmpty) return issue;
              return int.parse(text.trim()) <= (int.tryParse(threshold.text.trim()) ?? -1)
                  ? 'Target must exceed threshold' : null;
            }),
        ],
        TextFormField(controller: expiryDays, keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Near-expiry warning (days)'),
          validator: (text) => integer(text, 0, 3650)),
      ]),
    ))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: save, child: Text(bulk ? 'Apply to selected' : 'Save settings')),
    ],
  );
}
