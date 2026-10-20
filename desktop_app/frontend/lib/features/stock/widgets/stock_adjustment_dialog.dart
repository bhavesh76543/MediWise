import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/stock/widgets/stock_quantity_input.dart';

class AdjustmentEditor extends StatefulWidget {
  const AdjustmentEditor({super.key, required this.medicines});
  final List<Medicine> medicines;

  @override
  State<AdjustmentEditor> createState() => _AdjustmentEditorState();
}

class _AdjustmentEditorState extends State<AdjustmentEditor> {
  Medicine? selected;
  final form = GlobalKey<FormState>();
  int quantityFactor = 1;
  final change = TextEditingController();
  final notes = TextEditingController();
  String? error;

  @override
  void dispose() { change.dispose(); notes.dispose(); super.dispose(); }

  void _save() {
    if (!form.currentState!.validate()) return;
    final parsed = int.tryParse(change.text.trim());
    final amount = parsed == null ? null : parsed * quantityFactor;
    if (selected == null || amount == null || amount == 0 || amount < -2147483648 || amount > 2147483647) {
      setState(() => error = 'Select a batch and enter a nonzero quantity change');
      return;
    }
    Navigator.pop(context, {
      'medicine_id': selected!.id,
      'quantity_change': amount,
      'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Adjust stock'),
    content: SizedBox(width: 500, child: SingleChildScrollView(child: Form(key: form,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownMenu<Medicine>(width: 480, enableFilter: true, requestFocusOnTap: true,
        label: const Text('Medicine and batch'),
        dropdownMenuEntries: widget.medicines.map((m) => DropdownMenuEntry(
          value: m, label: '${m.name}  |  ${m.batch}  |  ${m.stockLabel}')).toList(),
        onSelected: (value) => setState(() { selected = value; quantityFactor = 1; })),
      StockQuantityInput(controller: change, medicine: selected,
        label: 'Quantity change (+ or -)', signed: true,
        onFactorChanged: (factor) => quantityFactor = factor),
      TextField(controller: notes, decoration: const InputDecoration(labelText: 'Reason / notes')),
      if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
    ])))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _save, child: const Text('Save adjustment')),
    ],
  );
}
