import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/medicine_repository.dart';
import '../models/medicine.dart';
import '../models/medicine_group.dart';
import 'medicine_form_screen.dart';

class MedicineDetailScreen extends StatefulWidget {
  const MedicineDetailScreen({super.key});

  static const routeName = '/medicines/detail';

  @override
  State<MedicineDetailScreen> createState() => _MedicineDetailScreenState();
}

class _MedicineDetailScreenState extends State<MedicineDetailScreen> {
  final _repository = MedicineRepository();

  late MedicineGroup _group;
  bool _didReadArguments = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didReadArguments) {
      return;
    }

    _group = ModalRoute.of(context)!.settings.arguments! as MedicineGroup;
    _didReadArguments = true;
  }

  Future<void> _openForm(Medicine medicine) async {
    await Navigator.pushNamed(
      context,
      MedicineFormScreen.routeName,
      arguments: medicine,
    );
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  Future<void> _deleteMedicine(Medicine medicine) async {
    await _repository.delete(medicine.id);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Batch ${medicine.batchNo ?? '-'} deleted')),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final nearestExpiry = _group.nearestExpiry == null
        ? 'No expiry'
        : DateFormat('dd MMM yyyy').format(_group.nearestExpiry!);

    return Scaffold(
      appBar: AppBar(
        title: Text(_group.name),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _group.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text('Total quantity: ${_group.totalQuantity}'),
                  Text('Batches: ${_group.batchCount}'),
                  Text('Nearest expiry: $nearestExpiry'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Batches',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          ..._group.batches.map(_buildBatchCard),
        ],
      ),
    );
  }

  Widget _buildBatchCard(Medicine medicine) {
    final expiry = medicine.expiryDate == null
        ? 'No expiry'
        : DateFormat('dd MMM yyyy').format(medicine.expiryDate!);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Batch ${medicine.batchNo ?? '-'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text('Expiry $expiry'),
                    Text('Qty ${medicine.quantity}'),
                    Text(
                      'Rate ${medicine.rate.toStringAsFixed(2)} | '
                      'MRP ${medicine.mrp.toStringAsFixed(2)}',
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') {
                    _openForm(medicine);
                  } else if (value == 'delete') {
                    _deleteMedicine(medicine);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit batch'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete batch'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
