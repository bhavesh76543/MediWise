import 'package:flutter/material.dart';

import 'api.dart';

class StockPage extends StatefulWidget {
  const StockPage({super.key});

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  final api = LocalApi();
  List<Medicine> medicines = [];
  List<Map<String, dynamic>> transactions = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final stock = await api.medicines();
      final ledger = await api.rows('/stock/transactions');
      if (mounted) {
        setState(() {
          medicines = stock;
          transactions = ledger;
        });
      }
    } catch (exception) {
      if (mounted) setState(() => error = '$exception');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _adjust() async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AdjustmentEditor(medicines: medicines),
    );
    if (data != null) await _submit('/stock/adjust', data);
  }

  Future<void> _submit(String path, Map<String, dynamic> data) async {
    try {
      await api.request('POST', path, data);
      await _load();
    } catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(28, 28, 28, 12),
          child: Wrap(alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12,
            children: [
              const Text('Stock history', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(onPressed: medicines.isEmpty ? null : _adjust,
                  icon: const Icon(Icons.tune), label: const Text('Adjust')),
                IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
              ]),
            ])),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        if (error != null) Padding(padding: const EdgeInsets.all(28), child: Text(error!)),
        if (!loading && error == null) Expanded(child: _historyList(transactions)),
      ],
    );
  }

  Widget _historyList(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return const Center(child: Text('No movements yet'));
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 24),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final row = rows[index];
        final change = row['quantity_change'] as int;
        return ListTile(
          leading: Icon(change >= 0 ? Icons.add_circle_outline : Icons.remove_circle_outline,
            color: change >= 0 ? const Color(0xFF087A51) : const Color(0xFFB34A3C)),
          title: Text('${row['medicine_name'] ?? 'Deleted medicine'}  |  ${row['type']}'),
          subtitle: Text('${row['created_at'].toString().replaceAll('T', ' ').substring(0, 16)}  |  ${row['notes'] ?? ''}'),
          trailing: Text('${change > 0 ? '+' : ''}$change',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        );
      },
    );
  }
}

class AdjustmentEditor extends StatefulWidget {
  const AdjustmentEditor({super.key, required this.medicines});
  final List<Medicine> medicines;

  @override
  State<AdjustmentEditor> createState() => _AdjustmentEditorState();
}

class _AdjustmentEditorState extends State<AdjustmentEditor> {
  Medicine? selected;
  final change = TextEditingController();
  final notes = TextEditingController();
  String? error;

  @override
  void dispose() { change.dispose(); notes.dispose(); super.dispose(); }

  void _save() {
    final amount = int.tryParse(change.text.trim());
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
    content: SizedBox(width: 500, child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownMenu<Medicine>(width: 480, enableFilter: true, requestFocusOnTap: true,
        label: const Text('Medicine and batch'),
        dropdownMenuEntries: widget.medicines.map((m) => DropdownMenuEntry(
          value: m, label: '${m.name}  |  ${m.batch}  |  Qty ${m.quantity}')).toList(),
        onSelected: (value) => setState(() => selected = value)),
      TextField(controller: change,
        decoration: const InputDecoration(labelText: 'Quantity change (+ or -)')),
      TextField(controller: notes, decoration: const InputDecoration(labelText: 'Reason / notes')),
      if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _save, child: const Text('Save adjustment')),
    ],
  );
}

