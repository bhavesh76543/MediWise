import 'package:flutter/material.dart';

import 'package:mediwise_pc/core/services/api_service.dart';

class PurchaseImportReviewScreen extends StatefulWidget {
  const PurchaseImportReviewScreen({super.key, this.rows = const [], required this.filename,
    required this.supplier, required this.mapping, this.loadRows});
  final List<Map<String, String>> rows;
  final String filename;
  final Map<String, dynamic> supplier;
  final Map<String, dynamic> mapping;
  final Future<List<Map<String, String>>> Function()? loadRows;

  @override
  State<PurchaseImportReviewScreen> createState() => _PurchaseImportReviewScreenState();
}

class _PurchaseImportReviewScreenState extends State<PurchaseImportReviewScreen> {
  late final rows = widget.rows.map((row) => Map<String, String>.from(row)).toList();
  final bill = TextEditingController();
  final date = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
  bool saving = false;
  bool loading = false;
  String? loadError;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.loadRows != null) _loadRows();
  }

  Future<void> _loadRows() async {
    setState(() { loading = true; loadError = null; });
    try {
      final imported = await widget.loadRows!();
      if (imported.isEmpty) throw const FormatException('No item rows found below the selected header');
      if (mounted) {
        setState(() {
          rows.clear();
          rows.addAll(imported.map((row) => Map<String, String>.from(row)));
        });
      }
    } catch (exception) {
      if (mounted) setState(() => loadError = '$exception');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  static const fields = {
    'medicine_name': ('Medicine name', 280.0),
    'batch_no': ('Batch', 140.0),
    'expiry_date': ('Expiry (YYYY-MM-DD)', 180.0),
    'quantity': ('Base quantity', 100.0),
    'rate': ('Rate / base unit', 130.0),
    'mrp': ('MRP / base unit', 130.0),
  };

  @override
  void dispose() {
    bill.dispose();
    date.dispose();
    super.dispose();
  }

  bool _validDate(String value) {
    final parsed = DateTime.tryParse(value);
    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) && parsed != null &&
        parsed.toIso8601String().substring(0, 10) == value;
  }

  String? _rowError(Map<String, String> row) {
    if (row['medicine_name']!.trim().isEmpty) return 'Medicine name is required';
    final qty = int.tryParse(row['quantity']!.trim());
    if (qty == null || qty <= 0 || qty > 2147483647) return 'Enter a positive whole quantity';
    for (final field in ['rate', 'mrp']) {
      if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(row[field]!.trim())) {
        return '${fields[field]!.$1}: use a non-negative amount with up to 2 decimals';
      }
    }
    final expiry = row['expiry_date']!.trim();
    if (expiry.isNotEmpty && !_validDate(expiry)) return 'Expiry must be a valid YYYY-MM-DD date';
    return null;
  }

  double _lineTotal(Map<String, String> row) {
    final quantity = int.tryParse(row['quantity']!.trim()) ?? 0;
    final rate = double.tryParse(row['rate']!.trim()) ?? 0;
    return rate.isFinite ? quantity * rate : 0;
  }

  Future<void> _save() async {
    if (saving || loading || loadError != null) return;
    if (rows.isEmpty || rows.any((row) => _rowError(row) != null)) {
      setState(() => error = 'Correct or remove the highlighted rows before saving');
      return;
    }
    if (!_validDate(date.text.trim())) {
      setState(() => error = 'Purchase date must be a valid YYYY-MM-DD date');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      await LocalApi().request('POST', '/purchases', {
        'supplier': widget.supplier,
        'excel_mapping': widget.mapping,
        'bill_no': bill.text.trim().isEmpty ? null : bill.text.trim(),
        'purchase_date': date.text.trim(),
        'notes': 'Imported from ${widget.filename}',
        'items': rows.map((row) => {
          'medicine_name': row['medicine_name']!.trim(),
          'batch_no': row['batch_no']!.trim().isEmpty ? null : row['batch_no']!.trim(),
          'expiry_date': row['expiry_date']!.trim().isEmpty ? null : row['expiry_date']!.trim(),
          'quantity': int.parse(row['quantity']!.trim()),
          'rate': row['rate']!.trim(),
          'mrp': row['mrp']!.trim(),
        }).toList(),
      });
      if (mounted) {
        setState(() => saving = false);
        Navigator.pop(context, true);
      }
    } catch (exception) {
      if (mounted) setState(() { error = '$exception'; saving = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (sum, row) => sum + _lineTotal(row));
    final invalid = rows.where((row) => _rowError(row) != null).length;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Review purchase import')),
        body: AbsorbPointer(absorbing: saving, child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 16, runSpacing: 12, children: [
              SizedBox(width: 320, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Tooltip(message: widget.supplier['name'].toString(), child: Text('Supplier: ${widget.supplier['name']}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                for (final field in ['phone', 'address', 'registration'])
                  if (widget.supplier[field]?.toString().isNotEmpty == true)
                    Tooltip(message: widget.supplier[field].toString(), child: Text(widget.supplier[field].toString(),
                      maxLines: 2, overflow: TextOverflow.ellipsis)),
              ])),
              SizedBox(width: 220, child: TextField(controller: bill,
                decoration: const InputDecoration(labelText: 'Bill number'))),
              SizedBox(width: 220, child: TextField(controller: date,
                decoration: const InputDecoration(labelText: 'Purchase date (YYYY-MM-DD)'))),
            ]),
            const SizedBox(height: 16),
            Text(loading ? 'Reading Excel rows...' : '${rows.length} items  |  $invalid rows need correction'),
            const SizedBox(height: 12),
            Expanded(child: loading ? const Center(child: CircularProgressIndicator())
              : loadError != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(loadError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  TextButton.icon(onPressed: _loadRows, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                ]))
              : SingleChildScrollView(scrollDirection: Axis.horizontal,
              child: SizedBox(width: 1290, child: Column(children: [
                SizedBox(height: 42, child: Row(children: [
                  const SizedBox(width: 65, child: Text('Excel row')),
                  for (final field in fields.values)
                    SizedBox(width: field.$2, child: Text(field.$1,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
                  const SizedBox(width: 110, child: Text('Amount')),
                ])),
                const Divider(height: 1),
                Expanded(child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final issue = _rowError(row);
                    return Container(
                      key: ValueKey(row['source_row']),
                      color: issue == null ? null : Theme.of(context).colorScheme.errorContainer,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          SizedBox(width: 65, child: Text(row['source_row']!)),
                          for (final field in fields.entries)
                            SizedBox(width: field.value.$2, child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: TextFormField(
                                key: ValueKey('${row['source_row']}:${field.key}'),
                                initialValue: row[field.key],
                                decoration: InputDecoration(isDense: true,
                                  border: const OutlineInputBorder(), labelText: field.value.$1),
                                onChanged: (value) => setState(() {
                                  row[field.key] = value;
                                  error = null;
                                }),
                              ),
                            )),
                          SizedBox(width: 110, child: Text(_lineTotal(row).toStringAsFixed(2))),
                          IconButton(tooltip: 'Remove row', icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() => rows.removeAt(index))),
                        ]),
                        if (issue != null) Padding(padding: const EdgeInsets.only(left: 65, top: 4),
                          child: Text(issue, style: TextStyle(
                            color: Theme.of(context).colorScheme.onErrorContainer))),
                      ]),
                    );
                  },
                )),
              ])),
            )),
            if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            const Divider(),
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16, runSpacing: 12, children: [
                Text('Total: Rs ${total.toStringAsFixed(2)}',
                  style: Theme.of(context).textTheme.titleMedium),
                FilledButton.icon(onPressed: saving || loading || loadError != null || rows.isEmpty ? null : _save,
                  icon: saving ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                  label: Text(saving ? 'Saving...' : 'Save purchase and update stock')),
              ]),
          ]),
        )),
      ),
    );
  }
}
