import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/stock/widgets/stock_quantity_input.dart';

class MedicineEditor extends StatefulWidget {
  const MedicineEditor({super.key, this.medicine});
  final Medicine? medicine;

  @override
  State<MedicineEditor> createState() => _MedicineEditorState();
}

class _MedicineEditorState extends State<MedicineEditor> {
  final formKey = GlobalKey<FormState>();
  int quantityFactor = 1;
  late final name = TextEditingController(text: widget.medicine?.name ?? '');
  late final batch = TextEditingController(text: widget.medicine?.batch ?? '');
  late final expiry = TextEditingController(text: widget.medicine?.expiry ?? '');
  late final quantity = TextEditingController(text: '${widget.medicine?.quantity ?? 0}');
  late final rate = TextEditingController(text: widget.medicine?.rate ?? '0.00');
  late final mrp = TextEditingController(text: widget.medicine?.mrp ?? '0.00');

  @override
  void dispose() {
    for (final controller in [name, batch, expiry, quantity, rate, mrp]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _money(String? text) {
    if (text == null || !RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(text.trim())) {
      return 'Enter an amount with up to 2 decimals';
    }
    return null;
  }

  String? _date(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final value = text.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
        DateTime.tryParse(value)?.toIso8601String().substring(0, 10) != value) {
      return 'Use YYYY-MM-DD';
    }
    return null;
  }

  Future<void> _chooseDate() async {
    final today = DateTime.now();
    final stored = DateTime.tryParse(expiry.text);
    final initial = stored != null && stored.year >= 2000 && stored.year <= 2100
        ? stored
        : today;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null) {
      expiry.text = selected.toIso8601String().substring(0, 10);
    }
  }

  void _submit() {
    if (!formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'medicine_name': name.text.trim(),
      'batch_no': batch.text.trim().isEmpty ? null : batch.text.trim(),
      'expiry_date': expiry.text.trim().isEmpty ? null : expiry.text.trim(),
      'quantity': int.parse(quantity.text.trim()) * quantityFactor,
      'rate': rate.text.trim(),
      'mrp': mrp.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.medicine == null ? 'Add medicine' : 'Edit medicine'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                validator: (text) => text == null || text.trim().isEmpty ? 'Required' : null,
              ),
              TextFormField(controller: batch, decoration: const InputDecoration(labelText: 'Batch number')),
              TextFormField(
                controller: expiry,
                decoration: InputDecoration(
                  labelText: 'Expiry date',
                  hintText: 'YYYY-MM-DD',
                  suffixIcon: IconButton(onPressed: _chooseDate, tooltip: 'Choose date', icon: const Icon(Icons.calendar_today_outlined)),
                ),
                validator: _date,
              ),
              StockQuantityInput(
                controller: quantity,
                medicine: widget.medicine,
                label: 'Stock quantity', allowZero: true,
                onFactorChanged: (factor) => quantityFactor = factor,
              ),
              TextFormField(controller: rate, decoration: InputDecoration(labelText: 'Rate per ${widget.medicine?.baseUnit ?? 'unit'}'), keyboardType: TextInputType.number, validator: _money),
              TextFormField(controller: mrp, decoration: InputDecoration(labelText: 'MRP per ${widget.medicine?.baseUnit ?? 'unit'}'), keyboardType: TextInputType.number, validator: _money),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
