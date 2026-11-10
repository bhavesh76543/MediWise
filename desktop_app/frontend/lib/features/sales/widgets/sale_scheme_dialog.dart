import 'package:flutter/material.dart';
import 'package:mediwise_pc/features/sales/data/sale_calculations.dart';

class SaleSchemeDialog extends StatefulWidget {
  const SaleSchemeDialog({super.key, required this.item});
  final Map<String, dynamic> item;

  @override
  State<SaleSchemeDialog> createState() => _SaleSchemeDialogState();
}

class _SaleSchemeDialogState extends State<SaleSchemeDialog> {
  final form = GlobalKey<FormState>();
  late final buy = TextEditingController(text: '${(widget.item['scheme_buy'] as int? ?? 0) > 0 ? widget.item['scheme_buy'] : 10}');
  late final free = TextEditingController(text: '${(widget.item['scheme_free'] as int? ?? 0) > 0 ? widget.item['scheme_free'] : 1}');
  String? error;

  @override
  void dispose() { buy.dispose(); free.dispose(); super.dispose(); }

  Map<String, dynamic> get draft => {...widget.item,
    'scheme_buy': int.tryParse(buy.text.trim()) ?? 0,
    'scheme_free': int.tryParse(free.text.trim()) ?? 0};

  String? _positive(String? value) {
    final amount = int.tryParse(value?.trim() ?? '');
    return amount == null || amount < 1 || amount > 2147483647 ? 'Enter a positive whole quantity' : null;
  }

  void _apply() {
    if (!form.currentState!.validate()) return;
    try {
      freeQuantity(draft);
      Navigator.pop(context, {'scheme_buy': draft['scheme_buy'], 'scheme_free': draft['scheme_free']});
    } on FormatException catch (exception) { setState(() => error = exception.message); }
  }

  @override
  Widget build(BuildContext context) {
    int? extra;
    try { extra = freeQuantity(draft); } on FormatException { extra = null; }
    final unit = widget.item['_base_unit'] ?? 'unit';
    return AlertDialog(
      title: Text('${widget.item['medicine_name']}: scheme'),
      content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextFormField(controller: buy, decoration: InputDecoration(labelText: 'Buy ($unit)'),
            keyboardType: TextInputType.number, validator: _positive, onChanged: (_) => setState(() => error = null)),
          TextFormField(controller: free, decoration: InputDecoration(labelText: 'Get free ($unit)'),
            keyboardType: TextInputType.number, validator: _positive, onChanged: (_) => setState(() => error = null)),
          const SizedBox(height: 16),
          Text('Paid quantity: ${widget.item['quantity']} $unit'),
          if (extra != null) Text('Free: $extra $unit | Stock deduction: ${(widget.item['quantity'] as int) + extra} $unit'),
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ])))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        if ((widget.item['scheme_buy'] as int? ?? 0) > 0) TextButton(
          onPressed: () => Navigator.pop(context, {'scheme_buy': 0, 'scheme_free': 0}), child: const Text('Remove scheme')),
        FilledButton(onPressed: _apply, child: const Text('Apply scheme')),
      ],
    );
  }
}
