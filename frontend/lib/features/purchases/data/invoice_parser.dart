import '../models/invoice_parse_result.dart';

class InvoiceParser {
  InvoiceParseResult parse(String rawText) {
    final lines = rawText
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final upperLines = lines.map((line) => line.toUpperCase()).toList();
    final upperText = upperLines.join('\n');

    final supplierName = _extractSupplier(lines, upperLines);
    final billNo = _firstMatch(upperText, RegExp(r'\b[A-Z]{2,}/\d{2}-\d{2}/\d+\b'));
    final purchaseDate = _extractPurchaseDate(upperText, billNo);
    final productNames = _extractProductNames(lines, upperLines);
    final quantities = _extractQuantities(upperLines, productNames.length);
    final batches = _extractBatches(upperText);
    final expiries = _extractExpiryDates(upperText, purchaseDate);
    final mrps = _extractDecimalColumn(upperLines, startLabel: 'MRP', endLabels: ['FOR SHREE', 'SBM/']);
    final rates = _extractDecimalColumn(upperLines, startLabel: 'TRADE', endLabels: ['DISC', 'GROSS']);

    final itemCount = [
      productNames.length,
      quantities.length,
      batches.length,
      expiries.length,
      mrps.length,
      rates.length,
    ].where((count) => count > 0).fold<int>(productNames.length, (min, count) => count < min ? count : min);

    final items = <InvoiceDraftItem>[
      for (var i = 0; i < itemCount; i++)
        InvoiceDraftItem(
          medicineName: productNames[i],
          quantity: quantities[i],
          batchNo: batches[i],
          expiryDate: expiries[i],
          mrp: mrps[i],
          rate: rates[i],
          confidence: 0.8,
        ),
    ];

    var confidence = 0.0;
    if (supplierName != null) confidence += 0.12;
    if (billNo != null) confidence += 0.12;
    if (purchaseDate != null) confidence += 0.12;
    if (items.isNotEmpty) confidence += 0.24;
    if (productNames.length == quantities.length) confidence += 0.10;
    if (productNames.length == batches.length) confidence += 0.10;
    if (productNames.length == expiries.length) confidence += 0.10;
    if (productNames.length == mrps.length && productNames.length == rates.length) confidence += 0.10;

    return InvoiceParseResult(
      supplierName: supplierName,
      billNo: billNo,
      purchaseDate: purchaseDate,
      items: items,
      confidence: confidence.clamp(0, 1),
      source: 'local_parser',
      notes:
          'Found products=${productNames.length}, qty=${quantities.length}, batches=${batches.length}, expiry=${expiries.length}, mrp=${mrps.length}, rate=${rates.length}',
    );
  }

  InvoiceParseResult fromQwen(Map<String, dynamic> result) {
    final items = (result['items'] as List? ?? [])
        .whereType<Map>()
        .map((item) {
          final name = item['medicine_name']?.toString().trim();
          final quantity = _toInt(item['quantity']);
          if (name == null || name.isEmpty || quantity == null || quantity <= 0) {
            return null;
          }
          return InvoiceDraftItem(
            medicineName: name,
            quantity: quantity,
            batchNo: item['batch_no']?.toString(),
            expiryDate: item['expiry_date']?.toString(),
            rate: _toDouble(item['rate']) ?? 0,
            mrp: _toDouble(item['mrp']) ?? 0,
            confidence: _toDouble(item['confidence']) ?? 0,
          );
        })
        .whereType<InvoiceDraftItem>()
        .toList();

    return InvoiceParseResult(
      supplierName: result['supplier_name']?.toString(),
      billNo: result['bill_no']?.toString(),
      purchaseDate: result['purchase_date']?.toString(),
      items: items,
      confidence: _toDouble(result['confidence']) ?? 0,
      source: 'qwen',
      notes: result['notes']?.toString(),
    );
  }

  String? _extractSupplier(List<String> lines, List<String> upperLines) {
    for (var i = 0; i < upperLines.length && i < 8; i++) {
      final line = upperLines[i];
      if (line.contains('INVOICE') || line.contains('GSTIN') || line.contains('PHONE')) {
        continue;
      }
      if (RegExp(r'[A-Z]').hasMatch(line) && line.length >= 4) {
        return lines[i];
      }
    }
    return null;
  }

  String? _extractPurchaseDate(String text, String? billNo) {
    final searchText = billNo == null ? text : text.substring(text.indexOf(billNo) + billNo.length);
    final match = RegExp(r'\b(\d{1,2})/(\d{1,2})/(\d{4})\b').firstMatch(searchText);
    if (match == null) return null;
    return _formatDate(match.group(1)!, match.group(2)!, match.group(3)!);
  }

  List<String> _extractProductNames(List<String> lines, List<String> upperLines) {
    final candidates = <String>[];
    var started = false;
    for (var i = 0; i < upperLines.length; i++) {
      final line = upperLines[i];
      if (line.contains('AMOUNT IN WORDS')) break;
      if (_looksLikeProductLine(line)) started = true;
      if (!started) continue;
      if (_isProductNoise(line)) continue;
      if (_looksLikeProductLine(line) || _looksLikeProductContinuation(line)) {
        candidates.add(lines[i]);
      }
    }

    final products = <String>[];
    for (final candidate in candidates) {
      final upper = candidate.toUpperCase();
      if (products.isNotEmpty &&
          (products.last.endsWith('&') ||
              products.last.toUpperCase().endsWith('WITH') ||
              _looksLikeProductContinuation(upper))) {
        products[products.length - 1] = '${products.last} $candidate';
      } else {
        products.add(candidate);
      }
    }
    return products;
  }

  List<int> _extractQuantities(List<String> upperLines, int productCount) {
    final values = <int>[];
    final start = upperLines.indexWhere((line) => line == 'OTY' || line == 'QTY' || line.contains('TOTAL QTY'));
    if (start < 0) return values;

    for (var i = start + 1; i < upperLines.length; i++) {
      final line = upperLines[i];
      if (line.contains('TERMS') || line.contains('BATCH')) break;
      final cleaned = line.replaceAll('BO', '80');
      final parsed = int.tryParse(cleaned);
      if (parsed != null) values.add(parsed);
    }

    if (values.length > productCount && values.take(values.length - 1).fold(0, (a, b) => a + b) == values.last) {
      values.removeLast();
    }
    return values.take(productCount).toList();
  }

  List<String> _extractBatches(String text) {
    final start = text.indexOf('BATCH NO');
    final end = text.indexOf('\nEXP.');
    final section = start >= 0 && end > start ? text.substring(start, end) : text;
    return RegExp(r'\b[A-Z]{2,}\d{6,}[A-Z0-9]*\b')
        .allMatches(section)
        .map((match) => match.group(0)!)
        .toList();
  }

  List<String> _extractExpiryDates(String text, String? purchaseDate) {
    final expIndex = text.indexOf('\nEXP.');
    final mrpIndex = text.indexOf('\nMRP');
    if (expIndex < 0 || mrpIndex <= expIndex) return const [];

    final section = text.substring(expIndex, mrpIndex);
    final purchaseYear = purchaseDate == null ? 0 : int.tryParse(purchaseDate.substring(0, 4)) ?? 0;
    final result = <String>[];
    for (final match in RegExp(r'\b([A-Z]{3})\.?(\d{4})\b').allMatches(section)) {
      final month = _monthNumbers[match.group(1)];
      final year = int.tryParse(match.group(2)!);
      if (month == null || year == null) continue;
      if (purchaseYear > 0 && year <= purchaseYear) continue;
      result.add(_lastDayOfMonth(year, month));
    }
    return result;
  }

  List<double> _extractDecimalColumn(
    List<String> lines, {
    required String startLabel,
    required List<String> endLabels,
  }) {
    final values = <double>[];
    final start = lines.indexWhere((line) => line.contains(startLabel));
    if (start < 0) return values;

    for (var i = start + 1; i < lines.length; i++) {
      final line = lines[i];
      if (endLabels.any(line.contains)) break;
      final parsed = _toDouble(line);
      if (parsed != null) values.add(parsed);
    }
    return values;
  }

  bool _looksLikeProductLine(String line) {
    return line.contains('TABLET') ||
        line.contains('CAPSULE') ||
        line.contains('POWDER') ||
        line == 'ORS POWDER' ||
        line.contains('AMOXICILLIN') ||
        line.contains('IBUPROFEN') ||
        line.contains('DICLOFENAC');
  }

  bool _looksLikeProductContinuation(String line) {
    return line == 'TABLETS' ||
        line == 'CAPSULES' ||
        line.startsWith('CLAVULANATE') ||
        line.startsWith('VITAMIN');
  }

  bool _isProductNoise(String line) {
    return line == 'PRODUCT' ||
        line == 'S.N.' ||
        RegExp(r'^\d+$').hasMatch(line) ||
        line.contains('HSN') ||
        line.contains('PACK');
  }

  String? _firstMatch(String text, RegExp regex) => regex.firstMatch(text)?.group(0);

  String _formatDate(String day, String month, String year) {
    return '${year.padLeft(4, '0')}-${month.padLeft(2, '0')}-${day.padLeft(2, '0')}';
  }

  String _lastDayOfMonth(int year, int month) {
    final day = DateTime(year, month + 1, 0).day;
    return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    final cleaned = value?.toString().replaceAll(',', '').trim() ?? '';
    return double.tryParse(cleaned);
  }
}

const _monthNumbers = {
  'JAN': 1,
  'FEB': 2,
  'MAR': 3,
  'APR': 4,
  'MAY': 5,
  'JUN': 6,
  'JUL': 7,
  'AUG': 8,
  'SEP': 9,
  'OCT': 10,
  'NOV': 11,
  'DEC': 12,
};
