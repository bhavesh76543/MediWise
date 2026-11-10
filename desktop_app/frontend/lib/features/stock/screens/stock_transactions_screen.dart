import 'package:flutter/material.dart';

import 'package:mediwise_pc/core/services/api_service.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/stock/widgets/stock_adjustment_dialog.dart';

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
      final stock = await LocalDatabase.instance.medicines();
      final ledger = await LocalDatabase.instance.stockTransactions();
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
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Stock history', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('${transactions.length} recorded movements',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF687580))),
              ]),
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
          leading: Container(width: 36, height: 36,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(6),
              color: change >= 0 ? const Color(0xFFE7F3EE) : const Color(0xFFFAECEB)),
            child: Icon(change >= 0 ? Icons.south_west : Icons.north_east, size: 18,
              color: change >= 0 ? const Color(0xFF087A51) : const Color(0xFFB34A3C))),
          title: Text('${row['medicine_name'] ?? 'Deleted medicine'}  |  ${row['type']}'),
          subtitle: Text('${row['created_at'].toString().replaceAll('T', ' ').substring(0, 16)}  |  ${row['notes'] ?? ''}'),
          trailing: Text('${change > 0 ? '+' : ''}$change ${row['base_unit'] ?? 'unit'}',
            style: TextStyle(fontWeight: FontWeight.w600,
              color: change >= 0 ? const Color(0xFF087A51) : const Color(0xFFB34A3C))),
        );
      },
    );
  }
}
