import 'package:flutter/material.dart';

import '../data/medicine_repository.dart';
import '../models/medicine.dart';
import '../widgets/medicine_suggestion_field.dart';

class MedicineFormScreen extends StatefulWidget {
  const MedicineFormScreen({super.key});

  static const routeName = '/medicines/form';

  @override
  State<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends State<MedicineFormScreen> {
  final _repository = MedicineRepository();
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _mrpController = TextEditingController();
  final _rateController = TextEditingController();
  final _batchController = TextEditingController();
  final _expiryController = TextEditingController();
  final _quantityController = TextEditingController();
  late Future<List<Medicine>> _medicinesFuture =
      _repository.listPage(offset: 0, limit: 500);
  bool _isSaving = false;
  bool _didLoadInitialValues = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didLoadInitialValues) {
      return;
    }

    final medicine = ModalRoute.of(context)?.settings.arguments as Medicine?;
    if (medicine != null) {
      _nameController.text = medicine.medicineName;
      _mrpController.text = medicine.mrp.toStringAsFixed(2);
      _rateController.text = medicine.rate.toStringAsFixed(2);
      _batchController.text = medicine.batchNo ?? '';
      _expiryController.text = medicine.expiryDate == null
          ? ''
          : medicine.expiryDate!.toIso8601String().split('T').first;
      _quantityController.text = medicine.quantity.toString();
    }
    _didLoadInitialValues = true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _mrpController.dispose();
    _rateController.dispose();
    _batchController.dispose();
    _expiryController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);
    final medicine = ModalRoute.of(context)?.settings.arguments as Medicine?;
    final batchNo = _batchController.text.trim();
    final expiryDate = _expiryController.text.trim();

    try {
      if (medicine == null) {
        await _repository.create(
          medicineName: _nameController.text.trim(),
          mrp: double.parse(_mrpController.text.trim()),
          rate: double.parse(_rateController.text.trim()),
          batchNo: batchNo.isEmpty ? null : batchNo,
          expiryDate: expiryDate.isEmpty ? null : expiryDate,
          quantity: int.parse(_quantityController.text.trim()),
        );
      } else {
        await _repository.update(
          medicine.id,
          medicineName: _nameController.text.trim(),
          mrp: double.parse(_mrpController.text.trim()),
          rate: double.parse(_rateController.text.trim()),
          batchNo: batchNo.isEmpty ? null : batchNo,
          expiryDate: expiryDate.isEmpty ? null : expiryDate,
          quantity: int.parse(_quantityController.text.trim()),
        );
      }

      if (!mounted) {
        return;
      }
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final medicine = ModalRoute.of(context)?.settings.arguments as Medicine?;

    return Scaffold(
      appBar: AppBar(title: Text(medicine == null ? 'Add Medicine' : 'Edit Medicine')),
      body: FutureBuilder<List<Medicine>>(
        future: _medicinesFuture,
        builder: (context, snapshot) {
          final medicines = snapshot.data ?? [];
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                MedicineSuggestionField(
                  controller: _nameController,
                  medicines: medicines,
                  labelText: 'Medicine name',
                  validator: _required,
                  onSelected: (selected) {
                    _mrpController.text = selected.mrp.toStringAsFixed(2);
                    _rateController.text = selected.rate.toStringAsFixed(2);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _mrpController,
                  decoration: const InputDecoration(labelText: 'MRP'),
                  keyboardType: TextInputType.number,
                  validator: _validNumber,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rateController,
                  decoration: const InputDecoration(labelText: 'Rate'),
                  keyboardType: TextInputType.number,
                  validator: _validNumber,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _batchController,
                  decoration: const InputDecoration(labelText: 'Batch no'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _expiryController,
                  decoration: const InputDecoration(labelText: 'Expiry date YYYY-MM-DD'),
                  validator: _validOptionalDate,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _quantityController,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                  keyboardType: TextInputType.number,
                  validator: _validQuantity,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: Text(_isSaving ? 'Saving...' : 'Save medicine'),
                ),
              ],
            ),
          );
        },
        ),
    );
  }

  String? _required(String? value) {
    return value == null || value.trim().isEmpty ? 'Required' : null;
  }

  String? _validNumber(String? value) {
    final parsed = double.tryParse(value ?? '');
    return parsed == null || parsed < 0 ? 'Enter a valid number' : null;
  }

  String? _validQuantity(String? value) {
    final parsed = int.tryParse(value ?? '');
    return parsed == null || parsed < 0 ? 'Enter a valid quantity' : null;
  }

  String? _validOptionalDate(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return null;
    }
    return DateTime.tryParse(text) == null ? 'Use YYYY-MM-DD' : null;
  }
}
