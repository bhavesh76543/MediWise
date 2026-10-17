import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/services/media_picker_service.dart';
import '../../../core/services/ocr_service.dart';
import '../../../core/services/row_reconstruction_service.dart';
import '../../../core/widgets/image_crop_screen.dart';
import '../../medicines/data/medicine_repository.dart';
import '../../medicines/models/medicine.dart';
import '../../medicines/widgets/medicine_suggestion_field.dart';
import '../data/invoice_parser.dart';
import '../data/purchase_repository.dart';
import '../screens/invoice_review_screen.dart';

class PurchaseEntryScreen extends StatefulWidget {
  const PurchaseEntryScreen({super.key});

  static const routeName = '/purchases/new';

  @override
  State<PurchaseEntryScreen> createState() => _PurchaseEntryScreenState();
}

class _PurchaseEntryScreenState extends State<PurchaseEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mediaPicker = MediaPickerService();
  final _ocrService = OcrService();
  final _rowReconstructionService = RowReconstructionService();
  final _medicineRepository = MedicineRepository();
  final _invoiceParser = InvoiceParser();
  final _purchaseRepository = PurchaseRepository();
  final _billController = TextEditingController();
  final _supplierController = TextEditingController();
  final _medicineNameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _rateController = TextEditingController();
  final _mrpController = TextEditingController();
  final _batchController = TextEditingController();
  final _expiryController = TextEditingController();
  late Future<List<Medicine>> _medicinesFuture =
      _medicineRepository.listPage(offset: 0, limit: 200);
  Medicine? _selectedMedicine;
  bool _isNewMedicine = false;
  bool _isSaving = false;
  bool _isScanningInvoice = false;

  @override
  void dispose() {
    _billController.dispose();
    _supplierController.dispose();
    _medicineNameController.dispose();
    _quantityController.dispose();
    _rateController.dispose();
    _mrpController.dispose();
    _batchController.dispose();
    _expiryController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _purchaseRepository.create(
        billNo: _billController.text.trim(),
        supplierName: _supplierController.text.trim(),
        medicineId: _isNewMedicine ? null : _selectedMedicine?.id,
        medicineName: _isNewMedicine
            ? _medicineNameController.text.trim()
            : _selectedMedicine!.medicineName,
        quantity: int.parse(_quantityController.text.trim()),
        rate: double.parse(_rateController.text.trim()),
        mrp: double.parse(_mrpController.text.trim()),
        batchNo:
            _batchController.text.trim().isEmpty ? null : _batchController.text.trim(),
        expiryDate:
            _expiryController.text.trim().isEmpty ? null : _expiryController.text.trim(),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Purchase saved and stock increased')),
      );
      Navigator.pop(context, true);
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

  Future<void> _pickSupplierInvoice() async {
    final media = await _showMediaPicker(
      title: 'Scan supplier invoice',
    );
    if (media == null || !mounted) {
      return;
    }
    if (media.bytes == null && media.path == null) {
      _showPlaceholder('Could not read invoice image');
      return;
    }

    final croppedBytes = await Navigator.push<Uint8List?>(
      context,
      MaterialPageRoute(
        builder: (context) => ImageCropScreen(
          imageBytes: Uint8List.fromList(media.bytes ?? File(media.path!).readAsBytesSync()),
        ),
      ),
    );
    if (croppedBytes == null || !mounted) {
      return;
    }

    final file = File(
      '${Directory.systemTemp.path}/mediwise_invoice_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(croppedBytes, flush: true);

    setState(() => _isScanningInvoice = true);
    try {
      final ocrResult = await _ocrService.recognizeDetailedTextFromImagePath(file.path);
      final rows = _rowReconstructionService.reconstructRows(ocrResult.lines);
      debugPrint('INVOICE_SCAN_RAW_OCR_TEXT: ${ocrResult.rawText}');
      debugPrint('INVOICE_SCAN_RECONSTRUCTED_ROWS: ${const JsonEncoder.withIndent('  ').convert(rows.map((row) => row.toJson()).toList())}');

      var draft = _invoiceParser.parse(ocrResult.rawText);
      debugPrint('INVOICE_SCAN_LOCAL_PARSE_CONFIDENCE: ${draft.confidence}');
      debugPrint('INVOICE_SCAN_LOCAL_PARSE_NOTES: ${draft.notes}');

      if (!mounted) {
        return;
      }
      if (!draft.isConfident) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Low confidence extraction. Please verify carefully.'),
          ),
        );
      }
      final uploaded = await Navigator.pushNamed(
        context,
        InvoiceReviewScreen.routeName,
        arguments: draft,
      );
      if (uploaded == true && mounted) {
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) {
        setState(() => _isScanningInvoice = false);
      }
    }
  }

  Future<void> _pickExcelFile() async {
    _showPlaceholder('Import Excel');
  }

  Future<PickedMedia?> _showMediaPicker({
    required String title,
  }) {
    return showModalBottomSheet<PickedMedia?>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.camera_alt),
                  title: const Text('Take photo'),
                  onTap: () async {
                    final media = await _mediaPicker.pickImageFromCamera();
                    if (context.mounted) {
                      Navigator.pop(context, media);
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library),
                  title: const Text('Choose image'),
                  onTap: () async {
                    final media = await _mediaPicker.pickImageFromGallery();
                    if (context.mounted) {
                      Navigator.pop(context, media);
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showPlaceholder(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature will be added later')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Purchase Entry')),
      body: FutureBuilder<List<Medicine>>(
        future: _medicinesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(snapshot.error.toString()));
          }

          final medicines = snapshot.data ?? [];
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isScanningInvoice ? null : _pickSupplierInvoice,
                      icon: const Icon(Icons.document_scanner),
                      label: Text(_isScanningInvoice ? 'Scanning invoice...' : 'Scan supplier invoice'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickExcelFile,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Import Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showPlaceholder('Export Excel'),
                      icon: const Icon(Icons.download),
                      label: const Text('Export Excel'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _billController,
                  decoration: const InputDecoration(labelText: 'Purchase bill no'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _supplierController,
                  decoration: const InputDecoration(labelText: 'Supplier name'),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Existing'),
                      icon: Icon(Icons.inventory_2),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('New'),
                      icon: Icon(Icons.add),
                    ),
                  ],
                  selected: {_isNewMedicine},
                  onSelectionChanged: (selection) {
                    setState(() {
                      _isNewMedicine = selection.first;
                      _selectedMedicine = null;
                      _medicineNameController.clear();
                      _rateController.clear();
                      _mrpController.clear();
                      _batchController.clear();
                      _expiryController.clear();
                    });
                  },
                ),
                const SizedBox(height: 12),
                MedicineSuggestionField(
                  controller: _medicineNameController,
                  medicines: medicines,
                  labelText: _isNewMedicine ? 'Medicine name' : 'Search existing medicine',
                  validator: _validateMedicineSelection,
                  onChanged: (_) {
                    if (!_isNewMedicine) {
                      setState(() => _selectedMedicine = null);
                    }
                  },
                  onSelected: (medicine) {
                    setState(() {
                      _isNewMedicine = false;
                      _selectedMedicine = medicine;
                      _medicineNameController.text = medicine.medicineName;
                      _rateController.text = medicine.rate.toStringAsFixed(2);
                      _mrpController.text = medicine.mrp.toStringAsFixed(2);
                      _batchController.text = medicine.batchNo ?? '';
                      _expiryController.text = medicine.expiryDate == null
                          ? ''
                          : medicine.expiryDate!.toIso8601String().split('T').first;
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _batchController,
                  decoration: const InputDecoration(labelText: 'Batch no'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _expiryController,
                  decoration:
                      const InputDecoration(labelText: 'Expiry date YYYY-MM-DD'),
                  validator: _validOptionalDate,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _quantityController,
                  decoration: const InputDecoration(labelText: 'Quantity received'),
                  keyboardType: TextInputType.number,
                  validator: _validPositiveInteger,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rateController,
                  decoration: const InputDecoration(labelText: 'Purchase rate'),
                  keyboardType: TextInputType.number,
                  validator: _validNumber,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _mrpController,
                  decoration: const InputDecoration(labelText: 'MRP'),
                  keyboardType: TextInputType.number,
                  validator: _validNumber,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: Text(_isSaving ? 'Saving...' : 'Save purchase'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String? _validPositiveInteger(String? value) {
    final parsed = int.tryParse(value ?? '');
    return parsed == null || parsed <= 0 ? 'Enter quantity above 0' : null;
  }

  String? _validNumber(String? value) {
    final parsed = double.tryParse(value ?? '');
    return parsed == null || parsed < 0 ? 'Enter a valid number' : null;
  }

  String? _requiredWhenNew(String? value) {
    if (!_isNewMedicine) {
      return null;
    }
    return value == null || value.trim().isEmpty ? 'Enter medicine name' : null;
  }

  String? _validateMedicineSelection(String? value) {
    final text = value?.trim() ?? '';
    if (_isNewMedicine) {
      return text.isEmpty ? 'Enter medicine name' : null;
    }
    return _selectedMedicine == null ? 'Select medicine from suggestions' : null;
  }

  String? _validOptionalDate(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return null;
    }
    return DateTime.tryParse(text) == null ? 'Use YYYY-MM-DD' : null;
  }
}
