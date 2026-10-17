import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/widgets.dart';

class BillsPage extends StatefulWidget {
  const BillsPage({super.key, required this.api});
  final LocalApi api;
  @override
  State<BillsPage> createState() => _BillsPageState();
}
class _BillsPageState extends State<BillsPage> {
  String _path = '/sales';
  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.centerLeft,
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: SegmentedButton<String>(segments: const [
        ButtonSegment(value: '/sales', label: Text('Sales'), icon: Icon(Icons.receipt_long_outlined)),
        ButtonSegment(value: '/purchases', label: Text('Purchases'), icon: Icon(Icons.shopping_cart_outlined)),
        ButtonSegment(value: '/stock/exchanges', label: Text('Exchanges'), icon: Icon(Icons.swap_horiz)),
      ], selected: {_path}, onSelectionChanged: (value) => setState(() => _path = value.first))))),
    Expanded(child: PagedTable(api: widget.api, path: _path, minWidth: 800,
      columns: const [GridColumn('Bill / reference', 3), GridColumn('Date', 2), GridColumn('Party', 3), GridColumn('Total', 2), GridColumn('')],
      row: (bill) => [cell(bill['bill_no'] ?? bill['id'], strong: true),
        cell(dateText(bill['sale_date'] ?? bill['purchase_date'] ?? bill['exchange_date'])),
        cell(bill['customer_name'] ?? bill['supplier_name'] ?? bill['party_name']),
        cell(money(bill['total_amount'] as num)), const Icon(Icons.chevron_right, size: 20)],
      onTap: (bill) => showDialog<void>(context: context, builder: (_) => _BillDetails(api: widget.api, path: '$_path/${bill['id']}')),
      empty: 'No saved bills')),
  ]);
}

class _BillDetails extends StatefulWidget {
  const _BillDetails({required this.api, required this.path});
  final LocalApi api;
  final String path;
  @override
  State<_BillDetails> createState() => _BillDetailsState();
}
class _BillDetailsState extends State<_BillDetails> {
  late Future<dynamic> _future = widget.api.get(widget.path);
  @override
  Widget build(BuildContext context) => FormDialog(width: 1100, title: 'Saved bill',
    body: FutureBuilder<dynamic>(future: _future, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError) {
        return Column(children: [Text(snapshot.error.toString()),
        OutlinedButton.icon(onPressed: () => setState(() => _future = widget.api.get(widget.path)),
          icon: const Icon(Icons.refresh), label: const Text('Retry'))]);
      }
      final bill = Json.from(snapshot.data as Map);
      final lines = (bill['items'] as List).map((e) => Json.from(e as Map)).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SelectableText('Bill: ${bill['bill_no'] ?? bill['id']}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8), Text('Party: ${bill['customer_name'] ?? bill['supplier_name'] ?? bill['party_name'] ?? '-'}'),
        const SizedBox(height: 8), Text('Date: ${dateText(bill['sale_date'] ?? bill['purchase_date'] ?? bill['exchange_date'])}'),
        if (bill['exchange_type'] != null) Text('Exchange: ${bill['exchange_type']}'),
        const SizedBox(height: 16), SizedBox(height: 340, child: DeskTable(minWidth: 920,
          columns: const [GridColumn('Medicine', 4), GridColumn('Batch', 2), GridColumn('Expiry', 2), GridColumn('Qty'),
            GridColumn('MRP', 2), GridColumn('Rate', 2), GridColumn('Amount', 2)], length: lines.length,
          row: (i) { final line = lines[i]; return [cell(line['medicine_name']), cell(line['batch_no']),
            cell(dateText(line['expiry_date'])), cell(line['quantity']), cell(money(line['mrp'] as num)),
            cell(money(line['rate'] as num)), cell(money(line['total'] as num))]; })),
        const SizedBox(height: 16), Align(alignment: Alignment.centerRight,
          child: Text('Total  ${money(bill['total_amount'] as num)}', style: Theme.of(context).textTheme.titleLarge)),
        if ((bill['notes'] ?? '').toString().isNotEmpty) ...[const SizedBox(height: 16), Text('Notes: ${bill['notes']}')],
      ]);
    }), actions: [pendingButton('PDF / Print', Icons.print_outlined),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]);
}

class StockPage extends StatefulWidget {
  const StockPage({super.key, required this.api});
  final LocalApi api;
  @override
  State<StockPage> createState() => _StockPageState();
}
class _StockPageState extends State<StockPage> {
  final _search = TextEditingController();
  Medicine? _medicine;
  @override
  void dispose() { _search.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(16), child: Wrap(spacing: 12, runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: 320, child: MedicineSearch(api: widget.api, controller: _search,
          onSelected: (m) => setState(() => _medicine = m), onChanged: (_) {
            if (_medicine != null) setState(() => _medicine = null);
          })),
        if (_medicine != null) IconButton(tooltip: 'Clear filter', onPressed: () => setState(() { _medicine = null; _search.clear(); }), icon: const Icon(Icons.close)),
        FilledButton.icon(onPressed: () => showDialog<Json>(context: context, barrierDismissible: false,
          builder: (_) => _Adjustment(api: widget.api, medicine: _medicine)),
          icon: const Icon(Icons.tune), label: const Text('Adjust stock')),
      ])),
    Expanded(child: PagedTable(api: widget.api, path: '/stock/transactions',
      query: {if (_medicine != null) 'medicine_id': _medicine!.id}, minWidth: 1000,
      columns: const [GridColumn('Date', 2), GridColumn('Medicine', 3), GridColumn('Batch', 2),
        GridColumn('Movement', 2), GridColumn('Change'), GridColumn('Notes / reference', 3)],
      row: (data) {
        final change = (data['quantity_change'] as num).toInt();
        return [cell(dateText(data['created_at'])), cell(data['medicine_name'], strong: true), cell(data['batch_no']),
          cell(data['type'].toString().replaceAll('_', ' ')),
          cell('${change > 0 ? '+' : ''}$change', strong: true, color: change > 0 ? const Color(0xFF087F5B) : const Color(0xFFB42318)),
          cell(data['notes'] ?? data['reference_type'])];
      }, empty: 'No stock movements')),
  ]);
}

class _Adjustment extends StatefulWidget {
  const _Adjustment({required this.api, this.medicine});
  final LocalApi api;
  final Medicine? medicine;
  @override
  State<_Adjustment> createState() => _AdjustmentState();
}
class _AdjustmentState extends State<_Adjustment> {
  final _form = GlobalKey<FormState>();
  late Medicine? _medicine = widget.medicine;
  late final _name = TextEditingController(text: widget.medicine?.name ?? '');
  final _change = TextEditingController(), _notes = TextEditingController();
  late final _save = WriteSession(widget.api)..addListener(_changed);
  void _changed() { if (mounted) setState(() {}); }
  @override
  void dispose() { _name.dispose(); _change.dispose(); _notes.dispose(); _save.dispose(); super.dispose(); }
  Future<void> _submit() async {
    if (!_save.uncertain && !_form.currentState!.validate()) return;
    final result = await _save.save('POST', '/stock/adjust', {'medicine_id': _medicine!.id,
      'quantity_change': int.parse(_change.text.trim()), 'notes': _notes.text.trim()});
    if (mounted && result != null) Navigator.pop(context, result);
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: !_save.locked, child: FormDialog(title: 'Adjust stock',
    body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ExcludeFocus(excluding: _save.locked, child: AbsorbPointer(absorbing: _save.locked, child: Form(key: _form, child: Column(children: [
        MedicineSearch(api: widget.api, controller: _name, onSelected: (m) => setState(() => _medicine = m),
          onChanged: (_) => setState(() => _medicine = null), validator: (_) => _medicine == null ? 'Select a medicine batch' : null),
        if (_medicine != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('Batch ${_medicine!.batch ?? '-'} | Current quantity ${_medicine!.quantity}')),
        const SizedBox(height: 12), TextFormField(controller: _change, validator: (v) => validQuantity(v, signed: true),
          decoration: const InputDecoration(labelText: 'Quantity change (+ / -)')),
        const SizedBox(height: 16), TextFormField(controller: _notes, maxLength: 2000,
          decoration: const InputDecoration(labelText: 'Reason / notes', counterText: '')),
      ])))), writeError(_save),
    ]), actions: [TextButton(onPressed: _save.locked ? null : () => Navigator.pop(context), child: const Text('Cancel')),
      saveButton(_save, _submit, 'Save adjustment')]));
}
