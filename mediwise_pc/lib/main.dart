import 'package:flutter/material.dart';

import 'core/api.dart';
import 'core/models.dart';
import 'features/billing.dart';
import 'features/history.dart';
import 'features/medicines.dart';

void main() => runApp(const MediWiseDesktop());

class MediWiseDesktop extends StatelessWidget {
  const MediWiseDesktop({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MediWise Desktop', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF087F70)),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      visualDensity: VisualDensity.compact),
    home: const DesktopShell());
}

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});
  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final LocalApi _api = LocalApi();
  late Future<bool> _online = _check();
  int _selected = 0;
  static const _titles = ['Inventory', 'Purchase', 'Sale', 'Stock exchange',
    'Saved bills', 'Stock history'];
  Future<bool> _check() async {
    try { final result = await _api.get('/health'); return result['status'] == 'ok'; }
    catch (_) { return false; }
  }
  @override
  void dispose() { _api.close(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final expanded = MediaQuery.sizeOf(context).width >= 950;
    return Scaffold(body: SafeArea(child: Row(children: [
    NavigationRail(extended: expanded,
      minExtendedWidth: 205,
      leading: Padding(padding: const EdgeInsets.symmetric(vertical: 20),
        child: expanded
          ? const Text('MediWise', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))
          : const Icon(Icons.local_pharmacy_outlined)),
      selectedIndex: _selected, onDestinationSelected: (index) => setState(() => _selected = index),
      destinations: const [
        NavigationRailDestination(icon: Icon(Icons.inventory_2_outlined), label: Text('Inventory')),
        NavigationRailDestination(icon: Icon(Icons.shopping_cart_outlined), label: Text('Purchase')),
        NavigationRailDestination(icon: Icon(Icons.receipt_long_outlined), label: Text('Sale')),
        NavigationRailDestination(icon: Icon(Icons.swap_horiz), label: Text('Stock exchange')),
        NavigationRailDestination(icon: Icon(Icons.history), label: Text('Saved bills')),
        NavigationRailDestination(icon: Icon(Icons.timeline), label: Text('Stock history')),
      ]),
    const VerticalDivider(width: 1),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 60, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(children: [
          Text(_titles[_selected], style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          FutureBuilder<bool>(future: _online, builder: (context, snapshot) => Row(children: [
            Icon(Icons.circle, size: 10, color: snapshot.data == true ? Colors.green : Colors.red),
            const SizedBox(width: 8), Text(snapshot.data == true ? 'Local API connected' : 'Local API offline'),
          ])),
          IconButton(tooltip: 'Check connection', onPressed: () => setState(() => _online = _check()),
            icon: const Icon(Icons.refresh)),
        ]))),
      const Divider(height: 1),
      Expanded(child: IndexedStack(index: _selected, children: [
        MedicinesPage(api: _api),
        BillingPage(api: _api, kind: BillKind.purchase),
        BillingPage(api: _api, kind: BillKind.sale),
        BillingPage(api: _api, kind: BillKind.exchange),
        BillsPage(api: _api),
        StockPage(api: _api),
      ])),
    ])),
  ])));
  }
}
