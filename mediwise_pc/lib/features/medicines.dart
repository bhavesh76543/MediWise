import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/widgets.dart';

class MedicinesPage extends StatefulWidget {
  const MedicinesPage({super.key, required this.api});
  final LocalApi api;
  @override
  State<MedicinesPage> createState() => _MedicinesPageState();
}

class _MedicinesPageState extends State<MedicinesPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  int _version = 0;
  @override
  void dispose() { _debounce?.cancel(); _search.dispose(); super.dispose(); }

  Future<void> _form([Medicine? medicine]) async {
    final saved = await showDialog<bool>(context: context, barrierDismissible: false,
      builder: (_) => _MedicineForm(api: widget.api, medicine: medicine));
    if (mounted && saved == true) setState(() => _version++);
  }

  Future<void> _delete(Medicine medicine) async {
    final confirmed = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('Delete medicine batch?'),
      content: Text('${medicine.name}  |  ${medicine.batch ?? 'No batch'}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
      ]));
    if (confirmed != true) return;
    try {
      await widget.api.delete('/medicines/${medicine.id}');
      if (mounted) setState(() => _version++);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(16), child: Row(children: [
      Expanded(child: TextField(controller: _search, decoration: const InputDecoration(
        labelText: 'Search medicines or batches', prefixIcon: Icon(Icons.search)),
        onChanged: (value) { _debounce?.cancel(); _debounce = Timer(
          const Duration(milliseconds: 220), () { if (mounted) setState(() => _query = value.trim()); }); })),
      const SizedBox(width: 12),
      FilledButton.icon(onPressed: () => _form(), icon: const Icon(Icons.add),
        label: const Text('Medicine')),
    ])),
    Expanded(child: PagedTable(key: ValueKey('$_query-$_version'), api: widget.api,
      path: '/medicines', query: {'q': _query}, minWidth: 940,
      columns: const [GridColumn('Medicine', 4), GridColumn('Batch', 2),
        GridColumn('Expiry', 2), GridColumn('Quantity'), GridColumn('Rate', 2),
        GridColumn('MRP', 2), GridColumn('Actions', 2)],
      row: (data) {
        final medicine = Medicine.fromJson(data);
        return [cell(medicine.name, strong: true), cell(medicine.batch),
          cell(dateText(medicine.expiry)), cell(medicine.quantity),
          cell(money(medicine.rate)), cell(money(medicine.mrp)),
          Row(children: [
            IconButton(tooltip: 'Edit', onPressed: () => _form(medicine),
              icon: const Icon(Icons.edit_outlined, size: 18)),
            IconButton(tooltip: 'Delete', onPressed: () => _delete(medicine),
              icon: const Icon(Icons.delete_outline, size: 18)),
          ])];
      }, empty: 'No medicines found')),
  ]);
}

class _MedicineForm extends StatefulWidget {
  const _MedicineForm({required this.api, this.medicine});
  final LocalApi api;
  final Medicine? medicine;
  @override
  State<_MedicineForm> createState() => _MedicineFormState();
}

class _MedicineFormState extends State<_MedicineForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.medicine?.name ?? '');
  late final _batch = TextEditingController(text: widget.medicine?.batch ?? '');
  late final _expiry = TextEditingController(text: widget.medicine?.expiry ?? '');
  late final _quantity = TextEditingController(text: '${widget.medicine?.quantity ?? 0}');
  late final _rate = TextEditingController(text: (widget.medicine?.rate ?? 0).toStringAsFixed(2));
  late final _mrp = TextEditingController(text: (widget.medicine?.mrp ?? 0).toStringAsFixed(2));
  late final _save = WriteSession(widget.api)..addListener(_changed);
  void _changed() { if (mounted) setState(() {}); }
  @override
  void dispose() {
    for (final c in [_name, _batch, _expiry, _quantity, _rate, _mrp]) { c.dispose(); }
    _save.dispose(); super.dispose();
  }
  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final payload = <String, dynamic>{
      'medicine_name': _name.text.trim(),
      'batch_no': _batch.text.trim().isEmpty ? null : _batch.text.trim(),
      'expiry_date': _expiry.text.trim().isEmpty ? null : _expiry.text.trim(),
      'quantity': int.parse(_quantity.text.trim()),
      'rate': double.parse(_rate.text.trim()), 'mrp': double.parse(_mrp.text.trim()),
    };
    final result = await _save.save(widget.medicine == null ? 'POST' : 'PUT',
      widget.medicine == null ? '/medicines' : '/medicines/${widget.medicine!.id}', payload);
    if (mounted && result != null) Navigator.pop(context, true);
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: !_save.locked,
    child: FormDialog(title: widget.medicine == null ? 'Add medicine' : 'Edit medicine',
      body: AbsorbPointer(absorbing: _save.locked, child: Form(key: _form,
        child: Column(children: [
          TextFormField(controller: _name, validator: requiredText,
            decoration: const InputDecoration(labelText: 'Medicine name')),
          const SizedBox(height: 12),
          TextFormField(controller: _batch, maxLength: 100,
            decoration: const InputDecoration(labelText: 'Batch number', counterText: '')),
          const SizedBox(height: 12), DateField(controller: _expiry),
          const SizedBox(height: 12),
          TextFormField(controller: _quantity, validator: (value) {
            final count = int.tryParse(value?.trim() ?? '');
            return count == null || count < 0 ? 'Enter zero or more' : null;
          }, decoration: const InputDecoration(labelText: 'Quantity')),
          const SizedBox(height: 12),
          TextFormField(controller: _rate, validator: validMoney,
            decoration: const InputDecoration(labelText: 'Purchase rate')),
          const SizedBox(height: 12),
          TextFormField(controller: _mrp, validator: validMoney,
            decoration: const InputDecoration(labelText: 'MRP')),
          writeError(_save),
        ]))), actions: [
          TextButton(onPressed: _save.locked ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
          saveButton(_save, _submit, 'Save'),
        ]));
}
