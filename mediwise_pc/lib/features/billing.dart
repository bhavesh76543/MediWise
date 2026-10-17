import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/widgets.dart';

class BillingPage extends StatefulWidget {
  const BillingPage({super.key, required this.api, required this.kind});
  final LocalApi api;
  final BillKind kind;
  @override
  State<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends State<BillingPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _batch = TextEditingController(), _expiry = TextEditingController();
  final _qty = TextEditingController(text: '1'), _rate = TextEditingController(text: '0.00'), _mrp = TextEditingController(text: '0.00');
  final List<BillLine> _lines = [];
  Medicine? _selected;
  bool _existing = true, _reviewOpen = false;
  String _exchangeType = 'out';
  int? _editing;
  bool get _sale => widget.kind == BillKind.sale;
  bool get _purchase => widget.kind == BillKind.purchase;
  bool get _outgoing => _sale || (!_purchase && _exchangeType == 'out');
  int get _total => _lines.fold(0, (sum, line) => sum + line.totalPaise);

  @override
  void dispose() { for (final c in [_name, _batch, _expiry, _qty, _rate, _mrp]) { c.dispose(); } super.dispose(); }

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  void _clearEntry() {
    _form.currentState?.reset();
    _selected = null; _editing = null;
    _name.clear(); _batch.clear(); _expiry.clear();
    _qty.text = '1'; _rate.text = '0.00'; _mrp.text = '0.00';
  }

  void _select(Medicine medicine) {
    setState(() {
      _rate.text = (_sale ? medicine.mrp : medicine.rate).toStringAsFixed(2);
      _mrp.text = medicine.mrp.toStringAsFixed(2);
      if (_existing) {
        _selected = medicine;
        _batch.text = medicine.batch ?? '';
        _expiry.text = medicine.expiry ?? '';
      }
    });
  }

  void _add() {
    if (_reviewOpen || !_form.currentState!.validate()) return;
    if (_existing && _selected == null) { _message('Select an existing medicine batch.'); return; }
    if (_editing == null && _lines.length >= 500) { _message('A bill can contain at most 500 items.'); return; }
    final quantity = int.parse(_qty.text.trim());
    if (_existing && _outgoing) {
      var allocated = 0;
      for (var i = 0; i < _lines.length; i++) {
        if (i != _editing && _lines[i].medicineId == _selected!.id) allocated += _lines[i].quantity;
      }
      if (quantity + allocated > _selected!.quantity) {
        _message('Available stock: ${_selected!.quantity}. Already on this bill: $allocated.'); return;
      }
    }
    final line = BillLine(medicineId: _existing ? _selected!.id : null,
      name: _existing ? _selected!.name : _name.text.trim(),
      batch: _batch.text.trim().isEmpty ? null : _batch.text.trim(),
      expiry: _expiry.text.trim().isEmpty ? null : _expiry.text.trim(), quantity: quantity,
      ratePaise: paise(_rate.text), mrpPaise: paise(_mrp.text), available: _selected?.quantity);
    if (_total - (_editing == null ? 0 : _lines[_editing!].totalPaise) + line.totalPaise > 999999999999) {
      _message('The bill total exceeds the supported amount.'); return;
    }
    setState(() {
      if (_editing == null) { _lines.add(line); } else { _lines[_editing!] = line; }
      _clearEntry();
    });
    FocusScope.of(context).unfocus();
  }

  void _edit(int index) {
    if (_name.text.trim().isNotEmpty && _editing != index) {
      _message('Add or clear the current entry first.'); return;
    }
    final line = _lines[index];
    setState(() {
      _editing = index; _existing = line.medicineId != null;
      _name.text = line.name; _batch.text = line.batch ?? ''; _expiry.text = line.expiry ?? '';
      _qty.text = '${line.quantity}'; _rate.text = (line.ratePaise / 100).toStringAsFixed(2);
      _mrp.text = (line.mrpPaise / 100).toStringAsFixed(2);
      _selected = !_existing ? null : Medicine.fromJson({'id': line.medicineId, 'medicine_name': line.name,
        'batch_no': line.batch, 'expiry_date': line.expiry, 'quantity': line.available ?? 0,
        'rate': line.ratePaise / 100, 'mrp': line.mrpPaise / 100});
    });
  }

  Future<void> _review() async {
    if (_reviewOpen || _lines.isEmpty) return;
    if (_name.text.trim().isNotEmpty || _editing != null) {
      _message('Add or clear the current medicine before reviewing the bill.'); return;
    }
    setState(() => _reviewOpen = true);
    final result = await showDialog<Json>(context: context, barrierDismissible: false,
      builder: (_) => _BillReview(api: widget.api, kind: widget.kind,
        lines: List.unmodifiable(_lines), exchangeType: _exchangeType));
    if (!mounted) return;
    setState(() { _reviewOpen = false; if (result != null) { _lines.clear(); _clearEntry(); } });
    if (result != null) _message('Saved ${result['bill_no'] ?? 'stock exchange'} | ${money(result['total_amount'] as num)}');
  }

  Future<void> _discard() async {
    final discard = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Clear this unsaved bill?'), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep bill')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear bill')),
      ]));
    if (mounted && discard == true) setState(() { _lines.clear(); _clearEntry(); });
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(bindings: {
    const SingleActivator(LogicalKeyboardKey.enter, control: true): _add,
    const SingleActivator(LogicalKeyboardKey.keyS, control: true): _review,
  }, child: Focus(child: Column(children: [
    if (_purchase) Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Align(alignment: Alignment.centerLeft, child: Wrap(spacing: 8, runSpacing: 8, children: [
        pendingButton('Extract supplier invoice', Icons.document_scanner_outlined),
        pendingButton('Import Excel/CSV', Icons.upload_file), pendingButton('Export Excel/CSV', Icons.download),
      ]))),
    Flexible(flex: 4, child: SingleChildScrollView(padding: const EdgeInsets.all(16), child:
      Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: widget.kind == BillKind.exchange ?
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'out', label: Text('Exchange out'), icon: Icon(Icons.north_east)),
            ButtonSegment(value: 'in', label: Text('Exchange in'), icon: Icon(Icons.south_west))], selected: {_exchangeType},
            onSelectionChanged: _lines.isNotEmpty ? null : (value) => setState(() => _exchangeType = value.first))
        : SegmentedButton<bool>(segments: [const ButtonSegment(value: true, label: Text('Existing medicine'), icon: Icon(Icons.inventory_2_outlined)),
          ButtonSegment(value: false, label: Text(_sale ? 'Non-existing medicine' : 'New medicine / batch'), icon: const Icon(Icons.add))],
          selected: {_existing}, onSelectionChanged: (value) => setState(() { _existing = value.first; _clearEntry(); }))),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (context, bounds) {
          Widget field(double width, Widget child) => SizedBox(width: math.min(width, bounds.maxWidth), child: child);
          return Wrap(spacing: 12, runSpacing: 16, children: [
            field(360, MedicineSearch(api: widget.api, controller: _name, label: _existing ? 'Search medicine or batch' : 'Medicine name',
              validator: (value) => _existing ? (_selected == null ? 'Select a batch from suggestions' : null) : requiredText(value),
              onSelected: _select, onChanged: (_) { if (_selected != null) {
                setState(() {
                _selected = null; _batch.clear(); _expiry.clear(); _rate.text = '0.00'; _mrp.text = '0.00'; });
              } })),
            field(180, TextFormField(controller: _batch, readOnly: _existing,
              decoration: const InputDecoration(labelText: 'Batch number'), maxLength: 100, buildCounter: (context, {required currentLength, required isFocused, maxLength}) => null)),
            field(240, DateField(controller: _expiry, enabled: !_existing)),
            field(110, TextFormField(controller: _qty, validator: (v) => validQuantity(v),
              decoration: const InputDecoration(labelText: 'Quantity'))),
            field(140, TextFormField(controller: _rate, validator: validMoney,
              decoration: InputDecoration(labelText: _purchase ? 'Purchase rate' : 'Rate'))),
            field(140, TextFormField(controller: _mrp, validator: validMoney, readOnly: _existing && !_purchase,
              decoration: const InputDecoration(labelText: 'MRP'))),
          ]);
        }),
        const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilledButton.icon(onPressed: _add, icon: Icon(_editing == null ? Icons.add : Icons.check),
            label: Text(_editing == null ? 'Add to bill' : 'Update item')),
          TextButton(onPressed: () => setState(_clearEntry), child: Text(_editing == null ? 'Clear entry' : 'Cancel edit')),
          if (_selected != null) Text('Available: ${_selected!.quantity}', style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      ])))),
    const Divider(height: 1),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), child: Align(alignment: Alignment.centerLeft,
      child: Text('Bill items (${_lines.length})', style: Theme.of(context).textTheme.titleMedium))),
    Expanded(flex: 5, child: DeskTable(minWidth: 950, length: _lines.length,
      columns: const [GridColumn('Medicine', 4), GridColumn('Batch', 2), GridColumn('Expiry', 2),
        GridColumn('Qty'), GridColumn('Rate', 2), GridColumn('Amount', 2), GridColumn('Actions', 2)],
      empty: 'No items added', row: (i) {
        final line = _lines[i];
        return [Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          cell(line.name, strong: true), Text(line.medicineId == null ? 'Non-inventory' : 'Inventory', style: Theme.of(context).textTheme.bodySmall)]),
          cell(line.batch), cell(dateText(line.expiry)), cell(line.quantity), cell(money(line.ratePaise / 100)), cell(money(line.totalPaise / 100)),
          Row(children: [IconButton(tooltip: 'Edit item', onPressed: () => _edit(i), icon: const Icon(Icons.edit_outlined, size: 18)),
            IconButton(tooltip: 'Remove item', onPressed: () => setState(() {
              _lines.removeAt(i);
              if (_editing == i) { _clearEntry(); } else if (_editing != null && _editing! > i) { _editing = _editing! - 1; }
            }), icon: const Icon(Icons.close, size: 18))])];
      })),
    const Divider(height: 1), Padding(padding: const EdgeInsets.all(16), child: Wrap(alignment: WrapAlignment.end,
      spacing: 24, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        TextButton.icon(onPressed: _lines.isEmpty || _reviewOpen ? null : _discard,
          icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Clear bill')),
        Text('Total  ${money(_total / 100)}', style: Theme.of(context).textTheme.titleLarge),
        FilledButton.icon(onPressed: _lines.isEmpty || _reviewOpen ? null : _review,
          icon: const Icon(Icons.receipt_long_outlined), label: Text(_sale ? 'Make bill' : 'Review & save')),
      ])),
  ])));
}

class _BillReview extends StatefulWidget {
  const _BillReview({required this.api, required this.kind, required this.lines, required this.exchangeType});
  final LocalApi api;
  final BillKind kind;
  final List<BillLine> lines;
  final String exchangeType;
  @override
  State<_BillReview> createState() => _BillReviewState();
}

class _BillReviewState extends State<_BillReview> {
  final _form = GlobalKey<FormState>();
  final _bill = TextEditingController(), _party = TextEditingController(), _notes = TextEditingController();
  final _date = TextEditingController(text: isoDate(DateTime.now()));
  late final _save = WriteSession(widget.api)..addListener(_changed);
  bool get _sale => widget.kind == BillKind.sale;
  bool get _exchange => widget.kind == BillKind.exchange;
  int get _total => widget.lines.fold(0, (sum, item) => sum + item.totalPaise);
  void _changed() { if (mounted) setState(() {}); }
  @override
  void dispose() { for (final c in [_bill, _party, _notes, _date]) { c.dispose(); } _save.dispose(); super.dispose(); }
  Future<void> _submit() async {
    if (!_save.uncertain && !_form.currentState!.validate()) return;
    final path = _exchange ? '/stock/exchange' : _sale ? '/sales' : '/purchases';
    final payload = <String, dynamic>{
      if (!_exchange) 'bill_no': _bill.text.trim(),
      if (_exchange) 'exchange_type': widget.exchangeType,
      (_exchange ? 'party_name' : _sale ? 'customer_name' : 'supplier_name'): _party.text.trim(),
      (_exchange ? 'exchange_date' : _sale ? 'sale_date' : 'purchase_date'): _date.text.trim().isEmpty ? null : _date.text.trim(),
      'notes': _notes.text.trim(), 'items': widget.lines.map((e) => e.toJson(exchange: _exchange)).toList(),
    };
    final result = await _save.save('POST', path, payload);
    if (mounted && result != null) Navigator.pop(context, result);
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: !_save.locked, child:
    CallbackShortcuts(bindings: {const SingleActivator(LogicalKeyboardKey.keyS, control: true): _submit},
      child: FormDialog(width: 900, title: _exchange ? 'Review stock exchange' : _sale ? 'Sale bill' : 'Purchase bill',
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ExcludeFocus(excluding: _save.locked, child: AbsorbPointer(absorbing: _save.locked, child: Form(key: _form, child: Column(children: [
            if (!_exchange) ...[TextFormField(controller: _bill, autofocus: true, validator: requiredText, maxLength: 100,
              decoration: const InputDecoration(labelText: 'Bill number', counterText: '')), const SizedBox(height: 14)],
            TextFormField(controller: _party, maxLength: 250,
              decoration: InputDecoration(labelText: _exchange ? 'Party name' : _sale ? 'Customer name' : 'Supplier name', counterText: '')),
            const SizedBox(height: 14), DateField(controller: _date, label: 'Bill date'), const SizedBox(height: 14),
            TextFormField(controller: _notes, maxLength: 2000, decoration: const InputDecoration(labelText: 'Notes', counterText: '')),
          ])))), const SizedBox(height: 20),
          SizedBox(height: math.min(310, 54 + widget.lines.length * 64).toDouble(), child: DeskTable(minWidth: 720,
            length: widget.lines.length, columns: const [GridColumn('Medicine', 4), GridColumn('Batch', 2), GridColumn('Qty'),
              GridColumn('Rate', 2), GridColumn('Amount', 2)], row: (i) {
                final line = widget.lines[i];
                return [cell(line.name), cell(line.batch), cell(line.quantity), cell(money(line.ratePaise / 100)), cell(money(line.totalPaise / 100))];
              })), const SizedBox(height: 12),
          Align(alignment: Alignment.centerRight, child: Text('Total  ${money(_total / 100)}', style: Theme.of(context).textTheme.titleLarge)),
          writeError(_save),
        ]), actions: [TextButton(onPressed: _save.locked ? null : () => Navigator.pop(context), child: const Text('Back to items')),
          saveButton(_save, _submit, _exchange ? 'Save exchange' : 'Save bill')],
      )));
}
