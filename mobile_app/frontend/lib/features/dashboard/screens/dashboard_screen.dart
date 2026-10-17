import 'package:flutter/material.dart';

import '../../../core/services/api_service.dart';
import '../../medicines/screens/medicine_list_screen.dart';
import '../../purchases/screens/purchase_entry_screen.dart';
import '../../sales/screens/sale_entry_screen.dart';
import '../../stock/screens/stock_transactions_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  static const routeName = '/dashboard';

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final Future<String> _backendStatus = _loadBackendStatus();
  int _medicineListVersion = 0;

  Future<String> _loadBackendStatus() async {
    try {
      final response = await ApiService().get('/health');
      return response['status'] == 'ok' ? 'Connected' : 'Unknown';
    } catch (_) {
      return 'Offline';
    }
  }

  Future<void> _openRoute(String routeName) async {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    final changedStock = await Navigator.pushNamed(context, routeName);
    if (changedStock == true && mounted) {
      setState(() => _medicineListVersion++);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 720;
        if (isCompact) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Medicine Stock'),
            ),
            drawer: Drawer(
              child: SafeArea(
                child: _DashboardNav(
                  backendStatus: _backendStatus,
                  onOpenRoute: _openRoute,
                ),
              ),
            ),
            body: MedicineListContent(
              key: ValueKey(_medicineListVersion),
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: Row(
              children: [
                SizedBox(
                  width: 240,
                  child: _DashboardNav(
                    backendStatus: _backendStatus,
                    onOpenRoute: _openRoute,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                        child: Text(
                          'Medicine Stock',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      Expanded(
                        child: MedicineListContent(
                          key: ValueKey(_medicineListVersion),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DashboardNav extends StatelessWidget {
  const _DashboardNav({
    required this.backendStatus,
    required this.onOpenRoute,
  });

  final Future<String> backendStatus;
  final ValueChanged<String> onOpenRoute;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MediWise',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pharmacy ERP',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _SideNavButton(
            icon: Icons.add_shopping_cart,
            label: 'Purchase',
            onTap: () => onOpenRoute(PurchaseEntryScreen.routeName),
          ),
          _SideNavButton(
            icon: Icons.point_of_sale,
            label: 'Sale',
            onTap: () => onOpenRoute(SaleEntryScreen.routeName),
          ),
          _SideNavButton(
            icon: Icons.history,
            label: 'Stock History',
            onTap: () => onOpenRoute(StockTransactionsScreen.routeName),
          ),
          const Spacer(),
          FutureBuilder<String>(
            future: backendStatus,
            builder: (context, snapshot) {
              final status = snapshot.data ?? 'Checking';
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 10,
                      color: status == 'Connected' ? Colors.green : Colors.red,
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: Text('API $status')),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SideNavButton extends StatelessWidget {
  const _SideNavButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Icon(icon),
          title: Text(label),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          onTap: onTap,
        ),
      ),
    );
  }
}
