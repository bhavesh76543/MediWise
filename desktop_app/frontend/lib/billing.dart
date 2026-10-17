import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import 'api.dart';
import 'excel_mapping.dart';

class BillingPage extends StatefulWidget {
  const BillingPage({super.key, required this.purchase});
  final bool purchase;

  @override
  State<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends State<BillingPage> {
  final api = LocalApi();
  List<Medicine> medicines = [];
  List<Map<String, dynamic>> bills = [];
  bool loading = true;
  bool importing = false;
  String? error;

  String get path => widget.purchase ? '/purchases' : '/sales';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BillingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.purchase != widget.purchase) _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final stock = await api.medicines();
      final history = await api.rows(path);
      if (mounted) setState(() { medicines = stock; bills = history; });
    } catch (exception) {
      if (mounted) setState(() => error = '$exception');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _newBill() async {
    final draft = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => BillEditor(purchase: widget.purchase, medicines: medicines),
    );
    if (draft == null) return;
    try {
      await api.request('POST', path, draft);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.purchase ? 'Purchase saved; stock increased' : 'Sale saved')),
        );
      }
    } catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
    }
  }

  Future<void> _importExcel() async {
    try {
      const excelFiles = XTypeGroup(label: 'Excel files', extensions: ['xlsx', 'xls']);
      final file = await openFile(acceptedTypeGroups: [excelFiles]);
      if (file == null || !mounted) return;
      final mapping = await showExcelMapping(context, file.path);
      if (mapping == null || !mounted) return;
      setState(() => importing = true);
      final receipt = await api.uploadExcel(file.path, file.name, mapping);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Received ${receipt['filename']} (${receipt['bytes']} bytes)'),
        ));
      }
    } catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
      }
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> _showBill(Map<String, dynamic> bill) async {
    try {
      final detail = await api.request('GET', '$path/${bill['id']}') as Map<String, dynamic>;
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (context) {
        final items = (detail['items'] as List<dynamic>).cast<Map<String, dynamic>>();
        return AlertDialog(
          title: Text('${widget.purchase ? 'Purchase' : 'Sale'} ${detail['bill_no'] ?? ''}'),
          content: SizedBox(width: 700, child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${widget.purchase ? 'Supplier' : 'Customer'}: ${detail[widget.purchase ? 'supplier_name' : 'customer_name'] ?? '-'}'),
              const SizedBox(height: 12),
              ...items.map((item) => ListTile(
                dense: true,
                title: Text('${item['medicine_name']}  |  ${item['batch_no'] ?? '-'}'),
                subtitle: Text('Qty ${item['quantity']}  x  Rs ${item['rate']}'),
                trailing: Text('Rs ${item['total']}'),
              )),
              const Divider(),
              Align(alignment: Alignment.centerRight, child: Text('Total: Rs ${detail['total_amount']}',
                  style: Theme.of(context).textTheme.titleMedium)),
            ],
          ))),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
        );
      });
    } catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.purchase ? 'Purchases' : 'Sales';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 18),
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16, runSpacing: 12, children: [
            Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (widget.purchase)
                OutlinedButton.icon(
                  onPressed: importing ? null : _importExcel,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(importing ? 'Sending...' : 'Import Excel'),
                ),
              FilledButton.icon(onPressed: _newBill, icon: const Icon(Icons.add),
                label: Text(widget.purchase ? 'New purchase' : 'New sale')),
            ]),
          ]),
      ),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      if (error != null) Padding(padding: const EdgeInsets.all(28), child: Text(error!)),
      if (!loading && error == null) Expanded(child: bills.isEmpty
        ? Center(child: Text('No ${title.toLowerCase()} yet'))
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            itemCount: bills.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final bill = bills[index];
              return ListTile(
                title: Text(bill['bill_no']?.toString().isNotEmpty == true
                    ? bill['bill_no'].toString() : 'Bill ${bill['id'].toString().substring(0, 8)}'),
                subtitle: Text('${bill[widget.purchase ? 'supplier_name' : 'customer_name'] ?? '-'}  |  ${bill[widget.purchase ? 'purchase_date' : 'sale_date']}'),
                trailing: Text('Rs ${bill['total_amount']}'),
                onTap: () => _showBill(bill),
              );
            },
          )),
    ]);
  }
}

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
                subtitle: Text('Qty ${item['quantity']}  x  Rs ${item['rate']}'),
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

class BillLineEditor extends StatefulWidget {
  const BillLineEditor({super.key, required this.purchase, required this.medicines});
  final bool purchase;
  final List<Medicine> medicines;

  @override
  State<BillLineEditor> createState() => _BillLineEditorState();
}

class _BillLineEditorState extends State<BillLineEditor> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final batch = TextEditingController();
  final expiry = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final rate = TextEditingController(text: '0.00');
  final mrp = TextEditingController(text: '0.00');
  Medicine? selected;
  bool unlisted = false;
  bool selectionError = false;

  @override
  void dispose() {
    for (final controller in [name, batch, expiry, quantity, rate, mrp]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _select(Medicine? medicine) {
    setState(() { selected = medicine; selectionError = false; });
    if (medicine == null) return;
    name.text = medicine.name;
    batch.text = medicine.batch;
    expiry.text = medicine.expiry;
    rate.text = widget.purchase ? medicine.rate : medicine.mrp;
    mrp.text = medicine.mrp;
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
    if (!form.currentState!.validate()) return;
    Navigator.pop(context, {
      'medicine_id': unlisted ? null : selected!.id,
      'medicine_name': name.text.trim(),
      'batch_no': batch.text.trim().isEmpty ? null : batch.text.trim(),
      'expiry_date': expiry.text.trim().isEmpty ? null : expiry.text.trim(),
      'quantity': int.parse(quantity.text.trim()),
      'rate': rate.text.trim(),
      'mrp': mrp.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.purchase ? 'Purchase item' : 'Sale item'),
      content: SizedBox(width: 540, child: SingleChildScrollView(child: Form(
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
                selectionError = false;
                name.clear(); batch.clear(); expiry.clear();
              }),
            ),
            const SizedBox(height: 16),
            if (unlisted)
              TextFormField(controller: name,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                validator: (value) => value == null || value.trim().isEmpty ? 'Required' : null)
            else ...[
              DropdownMenu<Medicine>(
                width: 500,
                enableFilter: true,
                enableSearch: true,
                requestFocusOnTap: true,
                label: const Text('Search medicine and batch'),
                dropdownMenuEntries: widget.medicines.map((medicine) => DropdownMenuEntry(
                  value: medicine,
                  label: '${medicine.name}  |  ${medicine.batch.isEmpty ? '-' : medicine.batch}  |  Qty ${medicine.quantity}',
                )).toList(),
                onSelected: _select,
              ),
              if (selectionError) const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Select a medicine', style: TextStyle(color: Colors.red)),
              ),
            ],
            if (widget.purchase || unlisted) ...[
              TextFormField(controller: batch, decoration: const InputDecoration(labelText: 'Batch number')),
              TextFormField(controller: expiry,
                decoration: const InputDecoration(labelText: 'Expiry (YYYY-MM-DD)'), validator: _date),
            ],
            TextFormField(controller: quantity,
              decoration: InputDecoration(labelText: widget.purchase ? 'Quantity received' : 'Quantity sold'),
              validator: (value) {
                final parsed = int.tryParse(value?.trim() ?? '');
                return parsed == null || parsed <= 0 || parsed > 2147483647
                    ? 'Enter a positive quantity' : null;
              }),
            TextFormField(controller: rate,
              decoration: InputDecoration(labelText: widget.purchase ? 'Purchase rate' : 'Sale rate'),
              validator: _money),
            if (widget.purchase || unlisted)
              TextFormField(controller: mrp,
                decoration: const InputDecoration(labelText: 'MRP'), validator: _money),
          ]),
      ))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Add to bill')),
      ],
    );
  }
}
