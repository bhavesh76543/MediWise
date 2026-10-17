import 'package:flutter/material.dart';

import 'api.dart';
import 'billing.dart';
import 'stock.dart';

void main() => runApp(const MediWiseApp());

class MediWiseApp extends StatelessWidget {
  const MediWiseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediWise Desktop',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006E62)),
        scaffoldBackgroundColor: const Color(0xFFF7F9F8),
      ),
      home: const MedicineHome(),
    );
  }
}

class MedicineHome extends StatefulWidget {
  const MedicineHome({super.key});

  @override
  State<MedicineHome> createState() => _MedicineHomeState();
}

class _MedicineHomeState extends State<MedicineHome> {
  final api = LocalApi();
  final search = TextEditingController();
  List<Medicine> medicines = [];
  bool loading = true;
  String? error;
  int section = 0;

  void _openSection(int value) {
    setState(() => section = value);
    if (value == 0) _load();
  }

  @override
  void initState() {
    super.initState();
    search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await api.medicines();
      if (mounted) setState(() => medicines = rows);
    } catch (exception) {
      if (mounted) setState(() => error = 'Local backend unavailable: $exception');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _edit([Medicine? medicine]) async {
    final input = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => MedicineEditor(medicine: medicine),
    );
    if (input == null) return;
    try {
      if (medicine == null) {
        await api.request('POST', '/medicines', input);
      } else {
        await api.request('PUT', '/medicines/${medicine.id}', input);
      }
      await _load();
    } catch (exception) {
      _notify('$exception');
    }
  }

  Future<void> _delete(Medicine medicine) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete medicine?'),
        content: Text('${medicine.name} (${medicine.batch.isEmpty ? 'No batch' : medicine.batch}) will be removed from local stock.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await api.request('DELETE', '/medicines/${medicine.id}');
      await _load();
    } catch (exception) {
      _notify('$exception');
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final shown = medicines.where((item) =>
        item.name.toLowerCase().contains(query) || item.batch.toLowerCase().contains(query)).toList();
    final grouped = <String, List<Medicine>>{};
    for (final medicine in shown) {
      grouped.putIfAbsent(medicine.name.trim().toLowerCase(), () => []).add(medicine);
    }
    final groups = grouped.values.toList()
      ..sort((a, b) => a.first.name.toLowerCase().compareTo(b.first.name.toLowerCase()));
    for (final group in groups) {
      group.sort((a, b) {
        if (a.expiry.isEmpty) return b.expiry.isEmpty ? 0 : 1;
        if (b.expiry.isEmpty) return -1;
        return a.expiry.compareTo(b.expiry);
      });
    }
    return Scaffold(
      bottomNavigationBar: MediaQuery.sizeOf(context).width < 850
          ? NavigationBar(selectedIndex: section, onDestinationSelected: _openSection,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.medication_outlined), label: 'Medicines'),
                NavigationDestination(icon: Icon(Icons.shopping_cart_outlined), label: 'Purchases'),
                NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), label: 'Sales'),
                NavigationDestination(icon: Icon(Icons.history_outlined), label: 'Stock'),
              ])
          : null,
      body: Row(
        children: [
          if (MediaQuery.sizeOf(context).width >= 850)
            Container(
              width: 224,
              color: const Color(0xFFE5EBE8),
              padding: const EdgeInsets.fromLTRB(18, 30, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('MediWise', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text('Desktop ERP', style: TextStyle(color: Colors.grey.shade700)),
                  const SizedBox(height: 28),
                  ListTile(leading: const Icon(Icons.medication_outlined), title: const Text('Medicines'),
                    selected: section == 0, onTap: () => _openSection(0)),
                  ListTile(leading: const Icon(Icons.shopping_cart_outlined), title: const Text('Purchases'),
                    selected: section == 1, onTap: () => _openSection(1)),
                  ListTile(leading: const Icon(Icons.point_of_sale_outlined), title: const Text('Sales'),
                    selected: section == 2, onTap: () => _openSection(2)),
                  ListTile(leading: const Icon(Icons.history_outlined), title: const Text('Stock history'),
                    selected: section == 3, onTap: () => _openSection(3)),
                  const Spacer(),
                  const Row(children: [
                    Icon(Icons.computer, size: 18),
                    SizedBox(width: 8),
                    Text('Local database'),
                  ]),
                ],
              ),
            ),
          Expanded(
            child: section == 1 ? const BillingPage(key: ValueKey('purchases'), purchase: true)
              : section == 2 ? const BillingPage(key: ValueKey('sales'), purchase: false)
              : section == 3 ? const StockPage()
              : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 28, 28, 18),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      const Text('Medicine stock', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
                      FilledButton.icon(
                        onPressed: () => _edit(),
                        icon: const Icon(Icons.add),
                        label: const Text('Add medicine'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: search,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search medicine or batch',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh)),
                  ]),
                ),
                const SizedBox(height: 16),
                if (loading) const LinearProgressIndicator(minHeight: 2),
                if (error != null)
                  Padding(padding: const EdgeInsets.all(28), child: Text(error!, style: const TextStyle(color: Colors.red))),
                if (!loading && error == null)
                  Expanded(
                    child: groups.isEmpty
                        ? Center(child: Text(query.isEmpty ? 'No medicines yet' : 'No matches'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
                            itemCount: groups.length,
                            itemBuilder: (context, index) {
                              final batchRows = groups[index];
                              final total = batchRows.fold<int>(0, (sum, row) => sum + row.quantity);
                              final nearest = batchRows.firstWhere(
                                (row) => row.expiry.isNotEmpty,
                                orElse: () => batchRows.first,
                              ).expiry;
                              return ExpansionTile(
                                title: Row(children: [
                                  Expanded(child: Text(batchRows.first.name, maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                                  const SizedBox(width: 12),
                                  Text('Qty $total', style: const TextStyle(fontWeight: FontWeight.w600)),
                                ]),
                                subtitle: Text('${batchRows.length} batch${batchRows.length == 1 ? '' : 'es'}  |  Nearest expiry ${nearest.isEmpty ? '-' : nearest}'),
                                children: batchRows.map((item) => ListTile(
                                  contentPadding: const EdgeInsets.only(left: 28, right: 8),
                                  title: Text('Batch ${item.batch.isEmpty ? '-' : item.batch}  |  Qty ${item.quantity}'),
                                  subtitle: Text('Expiry ${item.expiry.isEmpty ? '-' : item.expiry}  |  Rate ${item.rate}  |  MRP ${item.mrp}'),
                                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                    IconButton(onPressed: () => _edit(item), tooltip: 'Edit batch', icon: const Icon(Icons.edit_outlined)),
                                    IconButton(onPressed: () => _delete(item), tooltip: 'Delete batch', icon: const Icon(Icons.delete_outline)),
                                  ]),
                                )).toList(),
                              );
                            },
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MedicineEditor extends StatefulWidget {
  const MedicineEditor({super.key, this.medicine});
  final Medicine? medicine;

  @override
  State<MedicineEditor> createState() => _MedicineEditorState();
}

class _MedicineEditorState extends State<MedicineEditor> {
  final formKey = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.medicine?.name ?? '');
  late final batch = TextEditingController(text: widget.medicine?.batch ?? '');
  late final expiry = TextEditingController(text: widget.medicine?.expiry ?? '');
  late final quantity = TextEditingController(text: '${widget.medicine?.quantity ?? 0}');
  late final rate = TextEditingController(text: widget.medicine?.rate ?? '0.00');
  late final mrp = TextEditingController(text: widget.medicine?.mrp ?? '0.00');

  @override
  void dispose() {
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
    final today = DateTime.now();
    final stored = DateTime.tryParse(expiry.text);
    final initial = stored != null && stored.year >= 2000 && stored.year <= 2100
        ? stored
        : today;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null) {
      expiry.text = selected.toIso8601String().substring(0, 10);
    }
  }

  void _submit() {
    if (!formKey.currentState!.validate()) return;
    Navigator.pop(context, {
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
      title: Text(widget.medicine == null ? 'Add medicine' : 'Edit medicine'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Medicine name'),
                validator: (text) => text == null || text.trim().isEmpty ? 'Required' : null,
              ),
              TextFormField(controller: batch, decoration: const InputDecoration(labelText: 'Batch number')),
              TextFormField(
                controller: expiry,
                decoration: InputDecoration(
                  labelText: 'Expiry date',
                  hintText: 'YYYY-MM-DD',
                  suffixIcon: IconButton(onPressed: _chooseDate, tooltip: 'Choose date', icon: const Icon(Icons.calendar_today_outlined)),
                ),
                validator: _date,
              ),
              TextFormField(
                controller: quantity,
                decoration: const InputDecoration(labelText: 'Quantity'),
                keyboardType: TextInputType.number,
                validator: (text) {
                  final value = int.tryParse(text?.trim() ?? '');
                  return value == null || value < 0 || value > 2147483647 ? 'Enter a valid quantity' : null;
                },
              ),
              TextFormField(controller: rate, decoration: const InputDecoration(labelText: 'Rate'), keyboardType: TextInputType.number, validator: _money),
              TextFormField(controller: mrp, decoration: const InputDecoration(labelText: 'MRP'), keyboardType: TextInputType.number, validator: _money),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
