import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/billing/widgets/bill_line_editor.dart';

class BillEditor extends StatefulWidget {
  const BillEditor({super.key, required this.purchase, required this.medicines});
  final bool purchase;
  final List<Medicine> medicines;

  @override
  State<BillEditor> createState() => _BillEditorState();
}

class _BillEditorState extends State<BillEditor> {
  final billNo = TextEditingController();
  final party = TextEditingController();
  final items = <Map<String, dynamic>>[];

  @override
  void dispose() {
    billNo.dispose();
    party.dispose();
    super.dispose();
  }

  Future<void> _addLine() async {
    final item = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => BillLineEditor(purchase: widget.purchase, medicines: widget.medicines),
    );
    if (item != null) setState(() => items.add(item));
  }

  void _save() {
    if (items.isEmpty) return;
    Navigator.pop(context, {
      'bill_no': billNo.text.trim().isEmpty ? null : billNo.text.trim(),
      widget.purchase ? 'supplier_name' : 'customer_name':
          party.text.trim().isEmpty ? null : party.text.trim(),
      'items': items,
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (sum, item) =>
        sum + (item['quantity'] as int) * (double.tryParse(item['rate'].toString()) ?? 0));
    return AlertDialog(
      title: Text(widget.purchase ? 'New purchase bill' : 'New sale bill'),
      content: SizedBox(width: 720, height: 500, child: Column(children: [
        Row(children: [
          Expanded(child: TextField(controller: billNo,
            decoration: const InputDecoration(labelText: 'Bill number'))),
          const SizedBox(width: 16),
          Expanded(child: TextField(controller: party, decoration: InputDecoration(
            labelText: widget.purchase ? 'Supplier' : 'Customer'))),
        ]),
        const SizedBox(height: 20),
        Align(alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(onPressed: _addLine, icon: const Icon(Icons.add),
            label: const Text('Add item'))),
        const SizedBox(height: 8),
        Expanded(child: items.isEmpty
          ? const Center(child: Text('Add at least one medicine'))
          : ListView.builder(itemCount: items.length, itemBuilder: (context, index) {
              final item = items[index];
              return ListTile(
                title: Text('${item['medicine_name']}  |  ${item['batch_no'] ?? '-'}'),
                subtitle: Text('${item['quantity']} ${item['_base_unit'] ?? 'unit'}  x  Rs ${item['rate']}'),
                trailing: IconButton(tooltip: 'Remove item', icon: const Icon(Icons.close),
                  onPressed: () => setState(() => items.removeAt(index))),
              );
            })),
        const Divider(),
        Align(alignment: Alignment.centerRight,
          child: Text('Total  Rs ${total.toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.titleMedium)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: items.isEmpty ? null : _save, child: const Text('Save bill')),
      ],
    );
  }
}
