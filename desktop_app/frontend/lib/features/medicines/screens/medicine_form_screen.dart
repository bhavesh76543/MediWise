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
  final quantityFocus = FocusNode();
  final expiryFocus = FocusNode();
  final rateFocus = FocusNode();
  final mrpFocus = FocusNode();
  bool choosingDate = false;
  int quantityFactor = 1;
  late final name = TextEditingController(text: widget.medicine?.name ?? '');
  late final batch = TextEditingController(text: widget.medicine?.batch ?? '');
  late final expiry = TextEditingController(text: widget.medicine?.expiry ?? '');
  late final quantity = TextEditingController(text: '${widget.medicine?.quantity ?? 0}');
  late final rate = TextEditingController(text: widget.medicine?.rate ?? '0.00');
  late final mrp = TextEditingController(text: widget.medicine?.mrp ?? '0.00');

  @override
  void initState() {
    super.initState();
    expiryFocus.addListener(_onExpiryFocus);
  }

  void _onExpiryFocus() {
    if (!expiryFocus.hasFocus || choosingDate) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && expiryFocus.hasFocus && !choosingDate) _chooseDate();
    });
  }

  @override
  void dispose() {
    quantityFocus.dispose();
    expiryFocus.removeListener(_onExpiryFocus);
    expiryFocus.dispose();
    rateFocus.dispose();
    mrpFocus.dispose();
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
    if (choosingDate || !mounted) return;
    choosingDate = true;
    final today = DateTime.now();
    final stored = DateTime.tryParse(expiry.text);
    final initial = stored != null && stored.year >= 2000 && stored.year <= 2100
        ? stored
        : today;
    try {
      final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
      if (!mounted) return;
      if (selected != null) {
        expiry.text = selected.toIso8601String().substring(0, 10);
      }
    } finally {
      if (mounted) {
        quantityFocus.requestFocus();
      }
      choosingDate = false;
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      contentPadding: const EdgeInsets.fromLTRB(28, 8, 28, 8),
      actionsPadding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
      title: Row(children: [
        const Icon(Icons.medication_outlined, color: Color(0xFF087F72)),
        const SizedBox(width: 12),
        Expanded(child: Text(widget.medicine == null ? 'Add medicine' : 'Edit medicine',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600))),
      ]),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(
                autofocus: true,
                textInputAction: TextInputAction.next,
                controller: name,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                validator: (text) => text == null || text.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 22),
              TextFormField(controller: batch, textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => expiryFocus.requestFocus(),
                decoration: const InputDecoration(labelText: 'Batch number')),
              const SizedBox(height: 22),
              TextFormField(
                controller: expiry,
                focusNode: expiryFocus,
                onTap: _chooseDate,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => quantityFocus.requestFocus(),
                decoration: InputDecoration(
                  labelText: 'Expiry date',
                  hintText: 'YYYY-MM-DD',
                  suffixIcon: IconButton(onPressed: _chooseDate, tooltip: 'Choose date', icon: const Icon(Icons.calendar_today_outlined)),
                ),
                validator: _date,
              ),
              const SizedBox(height: 22),
              StockQuantityInput(
                focusNode: quantityFocus,
                controller: quantity,
                medicine: widget.medicine,
                label: 'Stock quantity', allowZero: true,
                onFactorChanged: (factor) => quantityFactor = factor,
              ),
              const SizedBox(height: 22),
              TextFormField(controller: rate, focusNode: rateFocus,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => mrpFocus.requestFocus(),
                decoration: InputDecoration(labelText: 'Rate per ${widget.medicine?.baseUnit ?? 'unit'}'),
                keyboardType: TextInputType.number, validator: _money),
              const SizedBox(height: 22),
              TextFormField(controller: mrp, focusNode: mrpFocus,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(labelText: 'MRP per ${widget.medicine?.baseUnit ?? 'unit'}'),
                keyboardType: TextInputType.number, validator: _money),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(onPressed: _submit, icon: const Icon(Icons.check, size: 18),
          label: const Text('Save medicine')),
      ],
    );
  }
}
