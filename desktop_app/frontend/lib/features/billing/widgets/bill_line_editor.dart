import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/medicines/widgets/medicine_suggestion_field.dart';
import 'package:mediwise_pc/features/stock/widgets/stock_quantity_input.dart';
import 'package:mediwise_pc/features/sales/data/sale_calculations.dart';

class BillLineEditor extends StatefulWidget {
  const BillLineEditor({super.key, required this.purchase, required this.medicines, this.initialItem});
  final bool purchase;
  final List<Medicine> medicines;
  final Map<String, dynamic>? initialItem;

  @override
  State<BillLineEditor> createState() => _BillLineEditorState();
}

class _BillLineEditorState extends State<BillLineEditor> {
  final form = GlobalKey<FormState>();
  final quantityFocus = FocusNode();
  final rateFocus = FocusNode();
  final mrpFocus = FocusNode();
  final discountFocus = FocusNode();
  final discountTypeFocus = FocusNode();
  final addFocus = FocusNode();
  final name = TextEditingController();
  final batch = TextEditingController();
  final expiry = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final rate = TextEditingController(text: '0.00');
  final mrp = TextEditingController(text: '0.00');
  final discount = TextEditingController(text: '0.00');
  String discountType = 'amount';
  Medicine? selected;
  bool unlisted = false;
  bool selectionError = false;
  int quantityFactor = 1;

  Medicine? get unitMedicine {
    if (!unlisted) return selected;
    for (final medicine in widget.medicines) {
      if (medicine.key == name.text.trim().toLowerCase()) return medicine;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    if (item == null) return;
    unlisted = item['medicine_id'] == null;
    for (final medicine in widget.medicines) {
      if (medicine.id == item['medicine_id']) selected = medicine;
    }
    name.text = item['medicine_name']?.toString() ?? '';
    batch.text = item['batch_no']?.toString() ?? '';
    expiry.text = item['expiry_date']?.toString() ?? '';
    quantity.text = item['quantity'].toString();
    rate.text = item['rate'].toString();
    mrp.text = item['mrp'].toString();
    discount.text = item['discount_value']?.toString() ?? '0.00';
    discountType = item['discount_type']?.toString() ?? 'amount';
  }

  @override
  void dispose() {
    quantityFocus.dispose();
    for (final node in [rateFocus, mrpFocus, discountFocus, discountTypeFocus, addFocus]) {
      node.dispose();
    }
    for (final controller in [name, batch, expiry, quantity, rate, mrp, discount]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _select(Medicine? medicine) {
    setState(() { selected = medicine; selectionError = false; quantityFactor = 1; });
    if (medicine == null) return;
    name.text = medicine.name;
    batch.text = medicine.batch;
    expiry.text = medicine.expiry;
    rate.text = widget.purchase ? medicine.rate : medicine.mrp;
    mrp.text = medicine.mrp;
    if (!widget.purchase) quantityFocus.requestFocus();
  }

  String? _money(String? value) =>
      value == null || !RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(value.trim())
          ? 'Use an amount with up to 2 decimals' : null;

  String? _date(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final text = value.trim();
    final parsed = DateTime.tryParse(text);
    return parsed == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
        parsed.toIso8601String().substring(0, 10) != text ? 'Use YYYY-MM-DD' : null;
  }

  void _submit() {
    if (!unlisted && selected == null) {
      setState(() => selectionError = true);
      return;
    }
    if (discount.text.trim().isEmpty) discount.text = '0.00';
    if (!form.currentState!.validate()) return;
    Navigator.pop(context, {
      'medicine_id': unlisted ? null : selected!.id,
      'medicine_name': name.text.trim(),
      'batch_no': batch.text.trim().isEmpty ? null : batch.text.trim(),
      'expiry_date': expiry.text.trim().isEmpty ? null : expiry.text.trim(),
      'quantity': int.parse(quantity.text.trim()) * quantityFactor,
      'rate': rate.text.trim(),
      'mrp': mrp.text.trim(),
      '_base_unit': unitMedicine?.baseUnit ?? 'unit',
      if (!widget.purchase) ...{'discount_type': discountType, 'discount_value': discount.text.trim(),
        'scheme_buy': widget.initialItem?['scheme_buy'] ?? 0, 'scheme_free': widget.initialItem?['scheme_free'] ?? 0},
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.all(24),
      titlePadding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      contentPadding: const EdgeInsets.fromLTRB(28, 8, 28, 8),
      actionsPadding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
      title: Text(widget.initialItem != null ? 'Edit item' : widget.purchase ? 'Purchase item' : 'Sale item'),
      content: SizedBox(width: 720, child: SingleChildScrollView(child: Form(
        key: form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<bool>(
              segments: [
                const ButtonSegment(value: false, icon: Icon(Icons.inventory_2_outlined), label: Text('Existing')),
                ButtonSegment(value: true, icon: const Icon(Icons.add),
                  label: Text(widget.purchase ? 'New batch' : 'Unlisted')),
              ],
              selected: {unlisted},
              onSelectionChanged: (values) => setState(() {
                unlisted = values.first;
                selected = null;
                quantityFactor = 1;
                selectionError = false;
                name.clear(); batch.clear(); expiry.clear();
              }),
            ),
            const SizedBox(height: 16),
            if (unlisted)
              TextFormField(controller: name,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                onChanged: (_) => setState(() => quantityFactor = 1),
                validator: (value) => value == null || value.trim().isEmpty ? 'Required' : null)
            else ...[
              MedicineSuggestionField(
                autofocus: true,
                medicines: widget.medicines,
                initialMedicine: selected,
                onSelected: _select,
                onSubmitted: () => quantityFocus.requestFocus(),
              ),
              if (selectionError) const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Select a medicine', style: TextStyle(color: Colors.red)),
              ),
            ],
            const SizedBox(height: 22),
            if (widget.purchase || unlisted) ...[
              TextFormField(controller: batch, textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Batch number')),
              const SizedBox(height: 22),
              TextFormField(controller: expiry,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => quantityFocus.requestFocus(),
                decoration: const InputDecoration(labelText: 'Expiry (YYYY-MM-DD)'), validator: _date),
              const SizedBox(height: 22),
            ],
            StockQuantityInput(key: ValueKey('${unitMedicine?.id}:${unlisted ? name.text : ''}'), controller: quantity, medicine: unitMedicine,
              focusNode: quantityFocus,
              onUnitSelected: () => rateFocus.requestFocus(),
              label: widget.purchase ? 'Quantity received' : 'Quantity sold',
              onFactorChanged: (factor) => quantityFactor = factor),
            const SizedBox(height: 22),
            TextFormField(controller: rate,
              focusNode: rateFocus,
              textInputAction: TextInputAction.next,
              onFieldSubmitted: (_) => (widget.purchase || unlisted ? mrpFocus : discountFocus).requestFocus(),
              decoration: InputDecoration(labelText: '${widget.purchase ? 'Purchase rate' : 'Sale rate'} per ${unitMedicine?.baseUnit ?? 'unit'}'),
              validator: _money),
            if (widget.purchase || unlisted) ...[
              const SizedBox(height: 22),
              TextFormField(controller: mrp,
                focusNode: mrpFocus,
                textInputAction: TextInputAction.next,
                onFieldSubmitted: (_) => (widget.purchase ? addFocus : discountFocus).requestFocus(),
                decoration: InputDecoration(labelText: 'MRP per ${unitMedicine?.baseUnit ?? 'unit'}'), validator: _money),
            ],
            if (!widget.purchase) ...[
              const SizedBox(height: 22),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: TextFormField(controller: discount,
                  focusNode: discountFocus,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) {
                    if (discount.text.trim().isEmpty) discount.text = '0.00';
                    discountTypeFocus.requestFocus();
                  },
                  decoration: const InputDecoration(labelText: 'Item discount'), keyboardType: TextInputType.number,
                  validator: (text) {
                    if (text == null || text.trim().isEmpty) return null;
                    final issue = _money(text);
                    if (issue != null) return issue;
                    try {
                      discountCents((int.tryParse(quantity.text.trim()) ?? 0) * quantityFactor * moneyCents(rate.text), discountType, text);
                      return null;
                    } on FormatException catch (error) { return error.message; }
                  })),
                const SizedBox(width: 12),
                SizedBox(width: 140, child: DropdownButtonFormField<String>(isExpanded: true, initialValue: discountType,
                  focusNode: discountTypeFocus,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [DropdownMenuItem(value: 'amount', child: Text('Rs amount')),
                    DropdownMenuItem(value: 'percent', child: Text('Percent %'))],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => discountType = value);
                    addFocus.requestFocus();
                  })),
              ]),
            ],
          ]),
      ))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(focusNode: addFocus, onPressed: _submit,
          child: Text(widget.initialItem == null ? 'Add to bill' : 'Update item')),
      ],
    );
  }
}
