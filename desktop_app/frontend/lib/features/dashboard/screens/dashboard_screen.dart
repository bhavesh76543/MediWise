import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mediwise_pc/core/services/api_service.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/billing/screens/billing_screen.dart';
import 'package:mediwise_pc/features/stock/screens/stock_transactions_screen.dart';
import 'package:mediwise_pc/features/medicines/screens/medicine_form_screen.dart';
import 'package:mediwise_pc/features/stock/models/stock_alert.dart';
import 'package:mediwise_pc/features/stock/widgets/stock_settings_dialog.dart';
import 'package:mediwise_pc/features/accounting/data/accounting_preview_store.dart';
import 'package:mediwise_pc/features/accounting/screens/accounts_screen.dart';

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
  String stockFilter = 'All';
  final selected = <String>{};
  Timer? alertClock;
  bool savingSettings = false;
  final accountingPreview = AccountingPreviewStore();

  void _openSection(int value) {
    setState(() => section = value);
    if (value == 0) _load();
  }

  KeyEventResult _navigateSections(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext?.widget is EditableText ||
        focusContext?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final direction = event.logicalKey == LogicalKeyboardKey.arrowDown ? 1
        : event.logicalKey == LogicalKeyboardKey.arrowUp ? -1 : 0;
    if (direction == 0) return KeyEventResult.ignored;
    final next = (section + direction).clamp(0, 4);
    if (next != section) _openSection(next);
    return KeyEventResult.handled;
  }

  @override
  void initState() {
    super.initState();
    search.addListener(() => setState(() {}));
    alertClock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && section == 0) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    search.dispose();
    alertClock?.cancel();
    accountingPreview.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await LocalDatabase.instance.medicines();
      if (mounted) {
        setState(() {
          medicines = rows;
          selected.retainAll(rows.map((row) => row.key));
        });
      }
    } catch (exception) {
      if (mounted) setState(() => error = 'Local database unavailable: $exception');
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

  Future<void> _settings(List<Medicine> rows) async {
    if (savingSettings || rows.isEmpty) return;
    final settings = await showDialog<Map<String, dynamic>>(context: context,
      builder: (_) => StockSettingsDialog(medicines: rows));
    if (settings == null || !mounted) return;
    setState(() => savingSettings = true);
    try {
      await api.request('PUT', '/stock/settings', settings);
      await _load();
      _notify('Stock settings saved');
    } catch (exception) {
      _notify('$exception');
    } finally {
      if (mounted) setState(() => savingSettings = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final grouped = <String, List<Medicine>>{};
    for (final medicine in medicines) {
      grouped.putIfAbsent(medicine.key, () => []).add(medicine);
    }
    for (final group in grouped.values) {
      group.sort((a, b) {
        if (a.expiry.isEmpty) return b.expiry.isEmpty ? 0 : 1;
        if (b.expiry.isEmpty) return -1;
        return a.expiry.compareTo(b.expiry);
      });
    }
    final alerts = grouped.values.map((group) => StockAlert(group)).toList()
      ..sort((a, b) => a.medicine.key.compareTo(b.medicine.key));
    bool matches(StockAlert alert, String filter) => switch (filter) {
      'Low stock' => alert.lowStock,
      'Near expiry' => alert.nearExpiry.isNotEmpty,
      'Expired' => alert.expired.isNotEmpty,
      'Reorder' => alert.reorderQuantity > 0,
      _ => true,
    };
    final shown = alerts.where((alert) => matches(alert, stockFilter) && alert.batches.any((item) =>
      item.name.toLowerCase().contains(query) || item.batch.toLowerCase().contains(query))).toList();
    final allSelected = shown.isNotEmpty && shown.every((alert) => selected.contains(alert.medicine.key));
    return Focus(
      autofocus: true,
      onKeyEvent: _navigateSections,
      child: Scaffold(
      bottomNavigationBar: MediaQuery.sizeOf(context).width < 850
          ? NavigationBar(selectedIndex: section, onDestinationSelected: _openSection,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.medication_outlined), label: 'Medicines'),
                NavigationDestination(icon: Icon(Icons.shopping_cart_outlined), label: 'Purchases'),
                NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), label: 'Sales'),
                NavigationDestination(icon: Icon(Icons.history_outlined), label: 'Stock'),
                NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'Accounts'),
              ])
          : null,
      body: Row(
        children: [
          if (MediaQuery.sizeOf(context).width >= 850)
            Container(
              width: 232,
              color: const Color(0xFF222C30),
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Row(children: [
                    Icon(Icons.local_pharmacy_outlined, color: Color(0xFF75D6C0), size: 28),
                    SizedBox(width: 10),
                    Text('MediWise', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: Colors.white)),
                  ])),
                  const Padding(padding: EdgeInsets.fromLTRB(10, 12, 0, 28),
                    child: Text('PHARMACY WORKSPACE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
                      color: Color(0xFF9FAFB5), letterSpacing: 0))),
                  _navigationItem(0, Icons.medication_outlined, 'Medicines'),
                  _navigationItem(1, Icons.shopping_cart_outlined, 'Purchases'),
                  _navigationItem(2, Icons.point_of_sale_outlined, 'Sales'),
                  _navigationItem(3, Icons.history_outlined, 'Stock history'),
                  _navigationItem(4, Icons.account_balance_wallet_outlined, 'Accounts'),
                  const Spacer(),
                  const Divider(color: Color(0xFF3A454A)),
                  const SizedBox(height: 12),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Row(children: [
                    Icon(section == 4 ? Icons.science_outlined : Icons.storage_outlined,
                      size: 17, color: const Color(0xFF75D6C0)),
                    const SizedBox(width: 10),
                    Text(section == 4 ? 'Session preview' : 'Local database',
                      style: const TextStyle(fontSize: 12, color: Color(0xFFC4CFD3))),
                  ])),
                ],
              ),
            ),
          Expanded(
            child: section == 1 ? const BillingPage(key: ValueKey('purchases'), purchase: true)
              : section == 2 ? const BillingPage(key: ValueKey('sales'), purchase: false)
              : section == 3 ? const StockPage()
              : section == 4 ? AccountsScreen(store: accountingPreview)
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
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Medicine stock', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('${alerts.length} medicines / ${medicines.length} batches',
                          style: const TextStyle(fontSize: 13, color: Color(0xFF687580))),
                      ]),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton.icon(
                        onPressed: selected.isEmpty || savingSettings ? null : () => _settings(
                          alerts.where((alert) => selected.contains(alert.medicine.key)).map((alert) => alert.medicine).toList()),
                        icon: const Icon(Icons.tune),
                        label: Text(savingSettings ? 'Saving...' : 'Set alerts (${selected.length})'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _edit(),
                        icon: const Icon(Icons.add),
                        label: const Text('Add medicine'),
                      ),
                      ]),
                    ],
                  ),
                ),
                if (!loading && error == null)
                  Padding(padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
                    child: LayoutBuilder(builder: (context, constraints) => Wrap(spacing: 0, runSpacing: 12, children: [
                      _stockSummary('Medicines', alerts.length, Icons.medication_outlined,
                        const Color(0xFF087F72), constraints.maxWidth),
                      _stockSummary('Low stock', alerts.where((a) => a.lowStock).length,
                        Icons.inventory_2_outlined, const Color(0xFFB57916), constraints.maxWidth),
                      _stockSummary('Near expiry', alerts.where((a) => a.nearExpiry.isNotEmpty).length,
                        Icons.schedule_outlined, const Color(0xFF526DA3), constraints.maxWidth),
                      _stockSummary('Expired', alerts.where((a) => a.expired.isNotEmpty).length,
                        Icons.event_busy_outlined, const Color(0xFFBB4A50), constraints.maxWidth),
                    ]))),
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
                Padding(padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Checkbox(value: allSelected, onChanged: loading ? null : (value) => setState(() {
                      final keys = shown.map((alert) => alert.medicine.key);
                      if (value == true) { selected.addAll(keys); } else { selected.removeAll(keys); }
                    })),
                    const Text('Select shown'),
                    for (final filter in ['All', 'Low stock', 'Near expiry', 'Expired', 'Reorder'])
                      FilterChip(label: Text('$filter (${alerts.where((alert) => matches(alert, filter)).length})'),
                        selected: stockFilter == filter,
                        onSelected: (_) => setState(() => stockFilter = filter)),
                  ])),
                const SizedBox(height: 12),
                if (loading) const LinearProgressIndicator(minHeight: 2),
                if (error != null)
                  Padding(padding: const EdgeInsets.all(28), child: Text(error!, style: const TextStyle(color: Colors.red))),
                if (!loading && error == null)
                  Expanded(
                    child: shown.isEmpty
                        ? Center(child: Text(query.isEmpty ? 'No medicines yet' : 'No matches'))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
                            itemCount: shown.length,
                            itemBuilder: (context, index) {
                              final alert = shown[index];
                              final batchRows = alert.batches;
                              final nearest = batchRows.firstWhere(
                                (row) => row.expiry.isNotEmpty,
                                orElse: () => batchRows.first,
                              ).expiry;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 1),
                                color: Colors.white,
                                child: ExpansionTile(
                                shape: const Border(bottom: BorderSide(color: Color(0xFFE5E9EC))),
                                collapsedShape: const Border(bottom: BorderSide(color: Color(0xFFE5E9EC))),
                                tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                key: PageStorageKey(batchRows.first.key),
                                leading: Checkbox(value: selected.contains(batchRows.first.key),
                                  onChanged: (value) => setState(() {
                                    if (value == true) { selected.add(batchRows.first.key); }
                                    else { selected.remove(batchRows.first.key); }
                                  })),
                                title: Row(children: [
                                  Expanded(child: Text(batchRows.first.name, maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                                  const SizedBox(width: 12),
                                  Text('${alert.total} ${batchRows.first.baseUnit}', style: const TextStyle(fontWeight: FontWeight.w600)),
                                  IconButton(tooltip: 'Units and stock alerts', icon: const Icon(Icons.tune),
                                    onPressed: savingSettings ? null : () => _settings([batchRows.first])),
                                ]),
                                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${batchRows.length} batch${batchRows.length == 1 ? '' : 'es'}  |  Nearest expiry ${nearest.isEmpty ? '-' : nearest}'),
                                  if (batchRows.first.packLabel.isNotEmpty) Text(batchRows.first.packLabel),
                                  Wrap(spacing: 12, children: [
                                    if (alert.lowStock) Text('Low stock: ${alert.usable} / threshold ${batchRows.first.lowStockThreshold}',
                                      style: const TextStyle(color: Color(0xFF9C3D10))),
                                    if (alert.nearExpiry.isNotEmpty) Text('Near expiry: ${alert.nearExpiry.length} batches',
                                      style: const TextStyle(color: Color(0xFF9C3D10))),
                                    if (alert.expired.isNotEmpty) Text('Expired: ${alert.expired.length} batches',
                                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                                    if (alert.reorderQuantity > 0) Text('Reorder ${alert.reorderQuantity} ${batchRows.first.baseUnit} | Target ${alert.target}',
                                      style: const TextStyle(color: Color(0xFF00695C))),
                                  ]),
                                ]),
                                children: batchRows.map((item) => ListTile(
                                  contentPadding: const EdgeInsets.only(left: 28, right: 8),
                                  title: Text('Batch ${item.batch.isEmpty ? '-' : item.batch}  |  ${item.stockLabel}'),
                                  subtitle: Text('Expiry ${item.expiry.isEmpty ? '-' : item.expiry}${alert.isExpired(item) ? ' (Expired)' : alert.isNearExpiry(item) ? ' (Near expiry)' : ''}  |  Rate ${item.rate} / ${item.baseUnit}  |  MRP ${item.mrp} / ${item.baseUnit}'),
                                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                    IconButton(onPressed: () => _edit(item), tooltip: 'Edit batch', icon: const Icon(Icons.edit_outlined)),
                                    IconButton(onPressed: () => _delete(item), tooltip: 'Delete batch', icon: const Icon(Icons.delete_outline)),
                                  ]),
                                )).toList(),
                              ));
                            },
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ));
  }

  Widget _navigationItem(int index, IconData icon, String label) {
    final active = section == index;
    return Padding(padding: const EdgeInsets.only(bottom: 5), child: Material(
      color: active ? const Color(0xFF35484A) : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(onTap: () => _openSection(index), borderRadius: BorderRadius.circular(6),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(children: [
            Icon(icon, size: 20, color: active ? const Color(0xFF83E0CB) : const Color(0xFFA9B9BF)),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: TextStyle(fontSize: 14,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? Colors.white : const Color(0xFFC8D2D6)))),
            if (active) const Icon(Icons.chevron_right, size: 16, color: Color(0xFF83E0CB)),
          ])),
      ),
    ));
  }

  Widget _stockSummary(String label, int count, IconData icon, Color color, double width) {
    return SizedBox(width: width / (width >= 650 ? 4 : 2), child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(color: Colors.white,
        border: Border(left: BorderSide(color: Color(0xFFE5E9EC)),
          bottom: BorderSide(color: Color(0xFFE5E9EC)))),
      child: Row(children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$count', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF687580))),
        ])),
      ]),
    ));
  }
}
