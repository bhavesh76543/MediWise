import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/services/image_preprocess_service.dart';
import '../../../core/services/media_picker_service.dart';
import '../../../core/services/ocr_service.dart';
import '../../../core/widgets/image_crop_screen.dart';
import '../../medicines/data/medicine_repository.dart';
import '../../medicines/models/medicine.dart';
import '../../medicines/widgets/medicine_suggestion_field.dart';
import '../data/medicine_ocr_parser.dart';
import '../data/medicine_scan_repository.dart';
import '../data/sale_repository.dart';

class SaleEntryScreen extends StatefulWidget {
  const SaleEntryScreen({super.key});

  static const routeName = '/sales/new';

  @override
  State<SaleEntryScreen> createState() => _SaleEntryScreenState();
}

class _SaleEntryScreenState extends State<SaleEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mediaPicker = MediaPickerService();
  final _ocrService = OcrService();
  final _imagePreprocessService = ImagePreprocessService();
  final _medicineOcrParser = MedicineOcrParser();
  final _medicineRepository = MedicineRepository();
  final _medicineScanRepository = MedicineScanRepository();
  final _saleRepository = SaleRepository();
  final _billController = TextEditingController();
  final _customerController = TextEditingController();
  final _medicineSearchController = TextEditingController();
  final _quantityController = TextEditingController();
  final _rateController = TextEditingController();
  late Future<List<Medicine>> _medicinesFuture =
      _medicineRepository.listPage(offset: 0, limit: 200);
  Medicine? _selectedMedicine;
  bool _isSaving = false;
  bool _isScanning = false;

  @override
  void dispose() {
    _billController.dispose();
    _customerController.dispose();
    _medicineSearchController.dispose();
    _quantityController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_selectedMedicine == null || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _saleRepository.create(
        billNo: _billController.text.trim(),
        customerName: _customerController.text.trim(),
        medicine: _selectedMedicine!,
        quantity: int.parse(_quantityController.text.trim()),
        rate: double.parse(_rateController.text.trim()),
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sale saved and stock reduced')),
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

  Future<void> _pickMedicineImage() async {
    final media = await _showMediaPicker(
      title: 'Scan medicine image',
    );
    if (media == null || !mounted) {
      return;
    }

    if (media.path == null) {
      _showMessage('OCR needs an image file path. Try this on Android.');
      return;
    }

    final croppedPath = await _cropAndSaveImage(media);
    if (croppedPath == null || !mounted) {
      return;
    }

    setState(() => _isScanning = true);
    try {
      final rawText = await _ocrService.recognizeTextFromImagePath(croppedPath);
      var preprocessed = await _imagePreprocessService.enhanceForOcr(croppedPath);
      if (!mounted) {
        return;
      }
      preprocessed = await _showPreprocessedImages(
        originalPath: croppedPath,
        initialPreprocessed: preprocessed,
      );
      if (!mounted) {
        return;
      }
      final contrastText = await _ocrService.recognizeTextFromImagePath(preprocessed.contrastPath);
      debugPrint('MEDICINE_SCAN_ORIGINAL_OCR_TEXT: $rawText');
      debugPrint('MEDICINE_SCAN_CONTRAST_OCR_TEXT: $contrastText');
      if (rawText.trim().isEmpty && contrastText.trim().isEmpty) {
        _showMessage('No text found in image');
        return;
      }

      final parserResult = _medicineOcrParser.parse(rawText);
      final contrastParserResult = _medicineOcrParser.parse(contrastText);
      final parserOptions = [
        (result: parserResult, text: rawText, source: 'local_parser_original'),
        (result: contrastParserResult, text: contrastText, source: 'local_parser_contrast'),
      ]..sort((a, b) => b.result.confidence.compareTo(a.result.confidence));
      final bestParser = parserOptions.first;
      final bestParserResult = bestParser.result;
      final bestText = bestParser.text;
      debugPrint(
        'MEDICINE_SCAN_LOCAL_PARSER: ${parserResult.toResultJson()} confidence=${parserResult.confidence}',
      );
      debugPrint(
        'MEDICINE_SCAN_CONTRAST_LOCAL_PARSER: ${contrastParserResult.toResultJson()} confidence=${contrastParserResult.confidence}',
      );

      final scan = bestParserResult.isConfident
          ? <String, dynamic>{
              'source': bestParser.source,
              'confidence': bestParserResult.confidence,
              'preprocessed_image_path': preprocessed.contrastPath,
              'result': bestParserResult.toResultJson(),
            }
          : await _medicineScanRepository.scan(bestText);
      scan['preprocessed_image_path'] = preprocessed.contrastPath;
      if (!mounted) {
        return;
      }
      debugPrint('MEDICINE_SCAN_FINAL_RESULT: $scan');
      _showMessage('Medicine scan completed');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessage(error.toString());
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  Future<String?> _cropAndSaveImage(PickedMedia media) async {
    final sourceBytes = media.bytes ?? await File(media.path!).readAsBytes();
    final croppedBytes = await Navigator.push<Uint8List?>(
      context,
      MaterialPageRoute(
        builder: (context) => ImageCropScreen(imageBytes: Uint8List.fromList(sourceBytes)),
      ),
    );
    if (croppedBytes == null) {
      return null;
    }

    final file = File(
      '${Directory.systemTemp.path}/mediwise_crop_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(croppedBytes, flush: true);
    return file.path;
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
    _showMessage('$feature will be added later');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<PreprocessedImage> _showPreprocessedImages({
    required String originalPath,
    required PreprocessedImage initialPreprocessed,
  }) async {
    return await showDialog<PreprocessedImage>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          child: _OcrPreviewScreen(
            originalPath: originalPath,
            initialPreprocessed: initialPreprocessed,
            imagePreprocessService: _imagePreprocessService,
          ),
        );
      },
    ) ??
        initialPreprocessed;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sale Entry')),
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
          if (medicines.isEmpty) {
            return const Center(child: Text('Add a medicine first'));
          }

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                OutlinedButton.icon(
                  onPressed: _isScanning ? null : _pickMedicineImage,
                  icon: const Icon(Icons.camera_alt),
                  label: Text(_isScanning ? 'Scanning...' : 'Scan medicine image'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _billController,
                  decoration: const InputDecoration(labelText: 'Sale bill no'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _customerController,
                  decoration: const InputDecoration(labelText: 'Customer name'),
                ),
                const SizedBox(height: 12),
                MedicineSuggestionField(
                  controller: _medicineSearchController,
                  medicines: medicines,
                  labelText: 'Search medicine',
                  validator: (_) => _selectedMedicine == null ? 'Select medicine from suggestions' : null,
                  onChanged: (_) {
                    setState(() => _selectedMedicine = null);
                  },
                  onSelected: (medicine) {
                    setState(() {
                      _selectedMedicine = medicine;
                      _medicineSearchController.text = medicine.medicineName;
                      _rateController.text = medicine.mrp.toStringAsFixed(2);
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _quantityController,
                  decoration: const InputDecoration(labelText: 'Quantity sold'),
                  keyboardType: TextInputType.number,
                  validator: _validPositiveInteger,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rateController,
                  decoration: const InputDecoration(labelText: 'Sale rate'),
                  keyboardType: TextInputType.number,
                  validator: _validNumber,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSaving ? null : _save,
                  child: Text(_isSaving ? 'Saving...' : 'Save sale'),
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
}

class _OcrPreviewScreen extends StatefulWidget {
  const _OcrPreviewScreen({
    required this.originalPath,
    required this.initialPreprocessed,
    required this.imagePreprocessService,
  });

  final String originalPath;
  final PreprocessedImage initialPreprocessed;
  final ImagePreprocessService imagePreprocessService;

  @override
  State<_OcrPreviewScreen> createState() => _OcrPreviewScreenState();
}

class _OcrPreviewScreenState extends State<_OcrPreviewScreen> {
  late PreprocessedImage _preprocessed = widget.initialPreprocessed;
  double _brightness = 1.02;
  bool _isUpdating = false;

  Future<void> _updateBrightness(double value) async {
    setState(() {
      _brightness = value;
      _isUpdating = true;
    });

    final updated = await widget.imagePreprocessService.enhanceForOcr(
      widget.originalPath,
      brightness: value,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _preprocessed = updated;
      _isUpdating = false;
    });
  }

  void _setBrightness(double value) {
    setState(() => _brightness = value);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('OCR images'),
          actions: [
            TextButton(
              onPressed: _isUpdating ? null : () => Navigator.pop(context, _preprocessed),
              child: const Text('Continue'),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Original'),
              Tab(text: 'Contrast'),
            ],
          ),
        ),
        body: Stack(
          children: [
            TabBarView(
              children: [
                _OcrPreviewImage(path: widget.originalPath),
                _OcrPreviewImage(path: _preprocessed.contrastPath),
              ],
            ),
            if (_isUpdating) const Center(child: CircularProgressIndicator()),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.brightness_6),
                    Expanded(
                      child: Slider(
                        value: _brightness,
                        min: 0.30,
                        max: 2.20,
                        divisions: 19,
                        label: _brightness.toStringAsFixed(2),
                        onChanged: _isUpdating ? null : _setBrightness,
                        onChangeEnd: _isUpdating ? null : _updateBrightness,
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(_brightness.toStringAsFixed(2)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isUpdating ? null : () => Navigator.pop(context, _preprocessed),
                    child: const Text('Continue OCR'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OcrPreviewImage extends StatelessWidget {
  const _OcrPreviewImage({
    required this.path,
  });

  final String path;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Image.file(
            File(path),
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
