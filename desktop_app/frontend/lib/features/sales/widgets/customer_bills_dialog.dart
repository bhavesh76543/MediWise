import 'package:flutter/material.dart';

class CustomerBillsDialog extends StatefulWidget {
  const CustomerBillsDialog({super.key, required this.customerName,
    required this.bills, required this.loadBill});
  final String customerName;
  final List<Map<String, dynamic>> bills;
  final Future<Map<String, dynamic>> Function(String id) loadBill;

  @override
  State<CustomerBillsDialog> createState() => _CustomerBillsDialogState();
}

class _CustomerBillsDialogState extends State<CustomerBillsDialog> {
  String? selectedId;
  Map<String, dynamic>? detail;
  bool loading = false;
  String? error;
  int request = 0;

  @override
  void initState() {
    super.initState();
    if (widget.bills.isNotEmpty) _select(widget.bills.first['id'] as String);
  }

  Future<void> _select(String id) async {
    final currentRequest = ++request;
    setState(() { selectedId = id; detail = null; loading = true; error = null; });
    try {
      final bill = await widget.loadBill(id);
      if (mounted && currentRequest == request) setState(() => detail = bill);
    } catch (exception) {
      if (mounted && currentRequest == request) setState(() => error = '$exception');
    } finally {
      if (mounted && currentRequest == request) setState(() => loading = false);
    }
  }

  Widget _billList() => ListView.separated(
    itemCount: widget.bills.length,
    separatorBuilder: (_, __) => const Divider(height: 1),
    itemBuilder: (context, index) {
      final bill = widget.bills[index];
      final number = bill['bill_no']?.toString();
      return ListTile(
        selected: bill['id'] == selectedId,
        selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
        title: Text(number == null || number.isEmpty ? 'Bill ${bill['id']}' : number,
          maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${bill['sale_date']}\nRs ${bill['total_amount']}'),
        isThreeLine: true,
        onTap: () => _select(bill['id'] as String),
      );
    },
  );

  Widget _medicineList() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(error!),
        TextButton.icon(onPressed: () => _select(selectedId!),
          icon: const Icon(Icons.refresh), label: const Text('Retry')),
      ]));
    }
    if (detail == null) return const Center(child: Text('Select a bill'));
    final billItems = (detail!['items'] as List<dynamic>).cast<Map<String, dynamic>>();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.all(12),
        child: Text('Bill ${detail!['bill_no'] ?? detail!['id']}  |  ${detail!['sale_date']}',
          style: Theme.of(context).textTheme.titleMedium)),
      Expanded(child: ListView.separated(itemCount: billItems.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = billItems[index];
          return ListTile(
            title: Text('${item['medicine_name']}'),
            subtitle: Text('Batch ${item['batch_no'] ?? '-'}  |  ${item['quantity']} ${item['base_unit'] ?? 'unit'}  |  Rate Rs ${item['rate']}'
              '${(item['scheme_buy'] as int? ?? 0) > 0 ? ' | Scheme ${item['scheme_buy']}+${item['scheme_free']} | Free ${item['free_quantity']}' : ''}'),
            trailing: Text('Rs ${item['total']}'),
          );
        },
      )),
      Padding(padding: const EdgeInsets.all(12),
        child: Text('Total: Rs ${detail!['total_amount']}',
          style: Theme.of(context).textTheme.titleMedium)),
    ]);
  }

  @override
  Widget build(BuildContext context) => Dialog(child: SizedBox(width: 980, height: 560,
    child: Padding(padding: const EdgeInsets.all(20), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${widget.customerName} - previous bills',
          style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Expanded(child: LayoutBuilder(builder: (context, constraints) =>
          constraints.maxWidth >= 700
            ? Row(children: [
                SizedBox(width: 250, child: _billList()),
                const VerticalDivider(width: 1),
                Expanded(child: _medicineList()),
              ])
            : Column(children: [
                SizedBox(height: 150, child: _billList()),
                const Divider(height: 1),
                Expanded(child: _medicineList()),
              ]),
        )),
        const Divider(),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: loading || detail == null ? null : () => Navigator.pop(context, detail),
            icon: const Icon(Icons.replay), label: const Text('Resell selected bill')),
        ]),
      ],
    )),
  ));
}
