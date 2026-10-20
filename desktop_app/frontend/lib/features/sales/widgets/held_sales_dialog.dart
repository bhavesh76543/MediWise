import 'package:flutter/material.dart';
import 'package:mediwise_pc/core/services/api_service.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';
import 'package:mediwise_pc/features/sales/data/sale_calculations.dart';

class HeldSalesDialog extends StatefulWidget {
  const HeldSalesDialog({super.key});
  @override
  State<HeldSalesDialog> createState() => _HeldSalesDialogState();
}

class _HeldSalesDialogState extends State<HeldSalesDialog> {
  List<Map<String, dynamic>> rows = [];
  bool loading = true;
  String? error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { loading = true; error = null; });
    try {
      final result = await LocalDatabase.instance.heldSales();
      if (mounted) setState(() => rows = result);
    } catch (exception) {
      if (mounted) setState(() => error = '$exception');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Delete held bill?'),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete'))]));
    if (confirmed != true || !mounted) return;
    setState(() => loading = true);
    try {
      await LocalApi().request('DELETE', '/sales/drafts/${row['id']}?version=${row['version']}');
      await _load();
    } catch (exception) {
      if (mounted) setState(() { error = '$exception'; loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Held bills'),
    content: SizedBox(width: 700, height: 380, child: Column(children: [
      if (loading) const LinearProgressIndicator(),
      if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      Expanded(child: rows.isEmpty && !loading ? const Center(child: Text('No held bills'))
        : ListView.separated(itemCount: rows.length, separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final row = rows[index];
            final draft = Map<String, dynamic>.from(row['draft'] as Map);
            final items = (draft['items'] as List).map((item) => Map<String, dynamic>.from(item as Map)).toList();
            final totals = calculateSale(items, draft['discount_type'] as String? ?? 'amount', draft['discount_value']);
            return ListTile(
              title: Text(draft['customer_name']?.toString() ?? 'Walk-in customer'),
              subtitle: Text('${items.length} items | ${row['updated_at']}'),
              onTap: loading ? null : () => Navigator.pop(context, row['id'] as String),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Rs ${centsText(totals['total']!)}'),
                IconButton(tooltip: 'Resume bill', onPressed: loading ? null : () => Navigator.pop(context, row['id'] as String),
                  icon: const Icon(Icons.play_arrow_outlined)),
                IconButton(tooltip: 'Delete held bill', onPressed: loading ? null : () => _delete(row),
                  icon: const Icon(Icons.delete_outline)),
              ]),
            );
          })),
    ])),
    actions: [IconButton(tooltip: 'Refresh held bills', onPressed: loading ? null : _load, icon: const Icon(Icons.refresh)),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  );
}
